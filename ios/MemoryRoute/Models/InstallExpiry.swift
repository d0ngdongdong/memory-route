import Foundation
import UserNotifications

/// Xcode로 설치한 앱이 언제까지 열리는지.
struct InstallExpiry: Equatable, Sendable {
    let date: Date

    /// 설치할 때 앱에 함께 들어간 프로비저닝 프로파일에서 읽는다. 시뮬레이터에는 없다.
    static let current = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap(InstallExpiry.init(profile:))

    init(date: Date) { self.date = date }

    /// 프로파일은 서명된 파일이고 그 안에 plist가 글자 그대로 들어 있다. 읽지 못하면 날짜를 추측하지 않는다.
    init?(profile: Data) {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let date = plist["ExpirationDate"] as? Date else { return nil }
        self.date = date
    }

    /// 다시 설치하라고 알리기 시작하는 시각. 만료 하루 전이다.
    var remindAt: Date { date.addingTimeInterval(-86_400) }

    func isDue(now: Date = .now) -> Bool { now >= remindAt }
}

/// 설치가 끝나기 하루 전에 보내는 알림.
@MainActor
enum InstallReminder {
    private static let id = "install-expiry"
    private static var center: UNUserNotificationCenter { .current() }

    static func status() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    static func requestAccess() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
        try await schedule()
    }

    /// 다시 설치하면 만료일이 바뀌므로 앱을 열 때마다 예약을 새로 맞춘다.
    static func schedule(_ expiry: InstallExpiry? = .current, now: Date = .now) async throws {
        guard let expiry, !expiry.isDue(now: now) else {
            // 이미 하루 안쪽이면 보낸 알림을 그대로 두고 홈에서 알린다.
            if expiry == nil { center.removePendingNotificationRequests(withIdentifiers: [id]) }
            return
        }
        center.removeDeliveredNotifications(withIdentifiers: [id])
        guard await status() == .authorized else { return }
        // 여행 중 시간대가 바뀌어도 같은 순간에 울리도록 남은 시간으로 예약한다.
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, expiry.remindAt.timeIntervalSince(now)), repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content(expiry), trigger: trigger))
    }

    private static func content(_ expiry: InstallExpiry) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "하루 뒤 Memory Route가 열리지 않아요"
        content.body = "먼저 백업한 다음 맥북에서 다시 설치해 주세요. 앱을 지우지 않으면 기록은 그대로 남아요."
        content.sound = .default
        return content
    }
}
