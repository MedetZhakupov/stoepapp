import SwiftData
import SwiftUI

@main
struct StoepApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.subscriptions)
                .tint(.accentColor)
                .font(.stoep(.body))
        }
        .modelContainer(for: [SavedHome.self, RecentHome.self])
    }
}
