import StoreKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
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
        .task { await model.subscriptions.start() }
        .subscriptionStatusTask(for: SubscriptionStore.groupID) { state in
            if let statuses = state.value {
                model.subscriptions.update(with: statuses)
            }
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
