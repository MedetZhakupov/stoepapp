import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("onboardingDone") private var onboardingDone = false
    @State private var pendingURL: URL?

    var body: some View {
        Group {
            if onboardingDone {
                MainTabView()
                    .transition(.opacity)
            } else {
                OnboardingView {
                    withAnimation { onboardingDone = true }
                }
                .transition(.opacity)
            }
        }
        .task { await model.pass.start() }
        // The report the backend sent depends on the pass proof it got, so fetch it again when that changes.
        .onChange(of: model.pass.passProof) { model.explore.reloadReportForPassChange() }
        .onChange(of: scenePhase) {
            // Expiry is computed on the device, so check again whenever the app comes back.
            if scenePhase == .active { Task { await model.pass.refresh() } }
        }
        .onOpenURL { url in
            // Links that arrive during onboarding are handled once it finishes.
            if onboardingDone { model.handle(url) } else { pendingURL = url }
        }
        .onChange(of: onboardingDone) {
            if onboardingDone, let url = pendingURL {
                pendingURL = nil
                model.handle(url)
            }
        }
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Tab("Explore", systemImage: "map", value: AppTab.explore) {
                ExploreView()
            }
            Tab("Saved", systemImage: "heart", value: AppTab.saved) {
                SavedView()
            }
        }
    }
}
