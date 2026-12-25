import CoreLocation
import MapKit

/// 좌표로 찾은 주소와 시간대.
struct Place: Sendable {
    var name = ""
    var address = ""
    var timeZone: TimeZone?
}

/// 주소 찾기와 현재 위치. 주소 찾기에는 인터넷이 필요하다.
@MainActor
enum Places {
    enum Failure: LocalizedError {
        case denied, unavailable

        var errorDescription: String? {
            switch self {
            case .denied: "위치 접근이 꺼져 있어요. 설정에서 허용하거나 지도에서 직접 골라 주세요."
            case .unavailable: "현재 위치를 찾지 못했어요. 지도에서 직접 골라 주세요."
            }
        }
    }

    static var canLocate: Bool {
        [.authorizedWhenInUse, .authorizedAlways].contains(CLLocationManager().authorizationStatus)
    }

    /// 인터넷이 없거나 5초 안에 답이 없으면 nil이다.
    static func lookup(_ coordinate: Coordinate) async -> Place? {
        let geocoder = CLGeocoder()
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            geocoder.cancelGeocode()
        }
        defer { timeout.cancel() }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return await withCheckedContinuation { continuation in
            geocoder.reverseGeocodeLocation(location, preferredLocale: Format.locale) { marks, _ in
                continuation.resume(returning: marks?.first.map { Place(address: address($0), timeZone: $0.timeZone) })
            }
        }
    }

    /// 아직 묻지 않았으면 권한을 묻고 현재 위치를 찾는다.
    static func current() async throws -> Coordinate {
        let manager = CLLocationManager()
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
            while manager.authorizationStatus == .notDetermined { try await Task.sleep(for: .milliseconds(200)) }
        }
        guard canLocate else { throw Failure.denied }
        return try await withThrowingTaskGroup(of: Coordinate?.self) { group in
            group.addTask {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let location = update.location { return Coordinate(location.coordinate) }
                }
                return nil
            }
            group.addTask {
                try await Task.sleep(for: .seconds(10))
                return nil
            }
            defer { group.cancelAll() }
            guard let found = try await group.next() ?? nil else { throw Failure.unavailable }
            return found
        }
    }

    /// 큰 지역부터 적고 겹치는 이름은 한 번만 쓴다. 예: 프랑스 파리 샹 드 마르스
    nonisolated static func address(_ mark: CLPlacemark) -> String {
        var parts: [String] = []
        for part in [mark.country, mark.administrativeArea, mark.locality, mark.subLocality,
                     mark.thoroughfare, mark.subThoroughfare] {
            if let part, !part.isEmpty, !parts.contains(part) { parts.append(part) }
        }
        return parts.joined(separator: " ")
    }
}
