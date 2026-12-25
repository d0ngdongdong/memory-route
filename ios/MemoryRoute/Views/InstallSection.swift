import SwiftUI
import UserNotifications

/// 설치 만료일과 만료 하루 전 알림.
struct InstallSection: View {
    let expiry: InstallExpiry?

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus?
    @State private var failure: String?

    var body: some View {
        Section {
            LabeledContent("설치 만료일", value: expiry.map { Format.dateTime($0.date) } ?? "확인할 수 없음")
            if expiry != nil {
                switch status {
                case .notDetermined:
                    Button("만료 하루 전에 알림 받기", systemImage: "bell") { Task { await turnOn() } }
                case .denied:
                    Button("설정 앱에서 알림 켜기", systemImage: "bell.slash") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                case nil:
                    EmptyView()
                default:
                    LabeledContent("하루 전 알림", value: "켜짐")
                }
            }
        } footer: {
            Text(failure ?? "만료되면 맥북에서 다시 설치할 때까지 앱이 열리지 않고 백업도 할 수 없어요. 앱을 지우지 말고 그 위에 설치하면 기록이 남아요.")
        }
        // 설정 앱에서 알림을 켜고 돌아온 경우에도 예약한다.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            status = await InstallReminder.status()
        }
    }

    private func turnOn() async {
        do {
            try await InstallReminder.requestAccess()
            failure = nil
        } catch {
            failure = "알림을 예약하지 못했어요. \(error.localizedDescription)"
        }
        status = await InstallReminder.status()
    }
}
