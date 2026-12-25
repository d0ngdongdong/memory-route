import AVFoundation
import CoreLocation
import ImageIO

struct Coordinate: Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    /// 범위를 벗어나거나 GPS가 값을 얻지 못해 0, 0으로 남긴 좌표는 버린다.
    init?(latitude: Double, longitude: Double) {
        guard abs(latitude) <= 90, abs(longitude) <= 180, latitude != 0 || longitude != 0 else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    init?(_ location: CLLocationCoordinate2D) {
        self.init(latitude: location.latitude, longitude: location.longitude)
    }

    /// 영상에 적힌 위치. 예: +48.8584+002.2945+035.000/
    init?(iso6709 text: String) {
        guard let match = text.prefixMatch(of: /([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)/),
              let latitude = Double(match.1), let longitude = Double(match.2) else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }

    var location: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

/// 사진이나 영상에 남아 있는 촬영 시간과 위치.
struct PhotoInfo: Equatable, Sendable {
    /// 사진 앱이 아는 절대 시각.
    var instant: Date?
    /// 카메라 시계에 보이던 시각. 시간대를 모르므로 GMT의 시각인 것처럼 담는다.
    var wallClock: Date?
    /// 카메라가 함께 적은 시차(초).
    var offset: Int?
    var coordinate: Coordinate?

    struct Stamp: Equatable {
        var date: Date
        var timeZone: TimeZone
        /// 시간대를 알 수 없어 휴대폰 시간대로 넣었으면 false.
        var isCertain: Bool
    }

    var hasTime: Bool { instant != nil || wallClock != nil }

    /// 시간대를 몰라도 정해지는 절대 시각.
    var takenAt: Date? {
        if let instant { return instant }
        guard let wallClock, let offset else { return nil }
        return wallClock.addingTimeInterval(-Double(offset))
    }

    /// 촬영지 시간대, 사진에 적힌 시차, 휴대폰 시간대 순서로 현지 시각을 정한다.
    func stamp(placeZone: TimeZone?, phoneZone: TimeZone) -> Stamp? {
        if let offset, let date = takenAt {
            if let placeZone { return Stamp(date: date, timeZone: placeZone, isCertain: true) }
            if coordinate == nil, phoneZone.secondsFromGMT(for: date) == offset {
                return Stamp(date: date, timeZone: phoneZone, isCertain: true)
            }
            guard let fixed = TimeZone(secondsFromGMT: offset) else { return nil }
            return Stamp(date: date, timeZone: fixed, isCertain: true)
        }
        let zone = placeZone ?? phoneZone
        // 시차가 없으면 사진 앱의 절대 시각은 짐작한 값이라, 카메라 시계의 시각을 그대로 살린다.
        if let clock = trustedWallClock {
            return Stamp(date: clock.keepingWallClock(from: .gmt, to: zone), timeZone: zone, isCertain: placeZone != nil)
        }
        return instant.map { Stamp(date: $0, timeZone: zone, isCertain: placeZone != nil) }
    }

    /// 사진 앱에서 날짜를 고쳤다면 파일 속 시각은 옛 값이다. 그때는 차이가 시차로 설명되지 않는다.
    private var trustedWallClock: Date? {
        guard let wallClock else { return nil }
        guard let instant else { return wallClock }
        let gap = wallClock.timeIntervalSince(instant)
        let quarter = 15.0 * 60
        let isOffset = (-12.0 * 3600 - 2 ... 14.0 * 3600 + 2).contains(gap)
            && abs(gap - (gap / quarter).rounded() * quarter) < 2
        return isOffset ? wallClock : nil
    }
}

extension PhotoInfo {
    init(imageSource source: CGImageSource) {
        let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let gps = all[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        wallClock = (exif[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap(Self.exifDate)
        offset = (exif[kCGImagePropertyExifOffsetTimeOriginal] as? String).flatMap(Self.seconds)
        if let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
           let longitude = gps[kCGImagePropertyGPSLongitude] as? Double {
            coordinate = Coordinate(
                latitude: gps[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -latitude : latitude,
                longitude: gps[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -longitude : longitude)
        }
    }

    init(video: AVAsset) async {
        let items = (try? await video.load(.metadata)) ?? []
        func text(_ id: AVMetadataIdentifier) async -> String? {
            guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: id).first else { return nil }
            return try? await item.load(.stringValue)
        }
        if let created = await text(.quickTimeMetadataCreationDate) { read(videoDate: created) }
        coordinate = await text(.quickTimeMetadataLocationISO6709).flatMap(Coordinate.init(iso6709:))
    }

    /// 예: 2026-04-12T18:00:00+0200
    mutating func read(videoDate text: String) {
        guard let match = text.wholeMatch(of: /(\d{4})-(\d\d)-(\d\d)T(\d\d:\d\d:\d\d)(Z|[+-]\d\d:?\d\d)/) else { return }
        wallClock = Self.exifDate("\(match.1):\(match.2):\(match.3) \(match.4)")
        offset = match.5 == "Z" ? 0 : Self.seconds(String(match.5))
    }

    /// 예: 2026:04:12 18:00:00
    private static func exifDate(_ text: String) -> Date? {
        guard let match = text.prefixMatch(of: /(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d):(\d\d)/),
              let day = LocalDay(rawValue: "\(match.1)-\(match.2)-\(match.3)"),
              let hour = Int(match.4), let minute = Int(match.5), let second = Int(match.6) else { return nil }
        return day.noon(in: .gmt).addingTimeInterval(Double((hour - 12) * 3600 + minute * 60 + second))
    }

    /// 예: +02:00
    private static func seconds(_ text: String) -> Int? {
        guard let match = text.prefixMatch(of: /([+-])(\d\d):?(\d\d)/),
              let hours = Int(match.2), let minutes = Int(match.3) else { return nil }
        return (hours * 3600 + minutes * 60) * (match.1 == "-" ? -1 : 1)
    }
}
