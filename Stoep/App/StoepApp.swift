import SwiftData
import SwiftUI

@main
struct StoepApp: App {
    @State private var model = AppModel()

    init() {
        // Navigation titles in Manrope (display for large titles), scaled with Dynamic Type.
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        let ink = UIColor(named: "Ink") ?? .label
        if let large = UIFont(name: Manrope.postScriptName(for: .heavy), size: 34),
           let inline = UIFont(name: Manrope.postScriptName(for: .bold), size: 17) {
            appearance.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large), .foregroundColor: ink, .kern: -0.6]
            appearance.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline), .foregroundColor: ink]
        }
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.pass)
                .environment(\.passActive, model.pass.isActive)
                .tint(.stoepAccent)
                .font(.stoep(.body))
        }
        .modelContainer(for: [SavedHome.self, RecentHome.self])
    }
}
