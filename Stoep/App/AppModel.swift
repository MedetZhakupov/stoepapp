import SwiftUI

enum AppTab: Hashable {
    case explore, saved
}

/// App-wide state: dependencies, the selected tab and deep links waiting to be handled.
@Observable
final class AppModel {
    let api: any StoepAPI
    let pass = PassStore()
    let explore: ExploreModel

    var selectedTab: AppTab = .explore

    init(api: any StoepAPI = APIEnvironment.makeClient()) {
        self.api = api
        explore = ExploreModel(api: api)
        explore.passProof = { [pass] in pass.passProof }
    }

    func handle(_ url: URL) {
        guard let link = AppLink(url: url) else { return }
        selectedTab = .explore
        switch link {
        case .openListing(let listing):
            Analytics.track(.shareUsed)
            explore.open(listingURL: listing)
        case .search(let query):
            explore.submitSearch(query)
        case .report(let bagId):
            explore.openReport(bagId: bagId)
        }
    }
}
