import SwiftData
import SwiftUI

@main
struct MemoryRouteApp: App {
    private let store = Result {
        let container = try Store.open()
        container.mainContext.removeOrphanedPreviews()
        return container
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch store {
                case .success(let container):
                    HomeView().modelContainer(container)
                case .failure(let error):
                    // 기록을 지우거나 새로 만들지 않고 그대로 둔다.
                    ContentUnavailableView {
                        Label("기록을 열지 못했어요", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text("앱을 지우지 말고 다시 열어 보세요. 앱을 지우면 기록도 사라져요.\n\n\(error.localizedDescription)")
                    }
                }
            }
            .tint(.brown80)
            .environment(\.locale, Format.locale)
        }
    }
}
