import SwiftUI

struct AboutView: View {
    @AppStorage("onboardingDone") private var onboardingDone = true
    @Environment(\.openURL) private var openURL
    @State private var showsManageSubscription = false

    var body: some View {
        List {
            Section {
                if SubscriptionStore.paywallEnabled {
                    Button("Manage subscription") { showsManageSubscription = true }
                }
                Button("Replay onboarding") { onboardingDone = false }
                Button("Language") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }

            Section {
                ForEach(DataSource.all) { source in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: source.name).font(.stoep(.headline))
                        Text(source.feeds).font(.stoep(.subheadline))
                        Text(verbatim: source.licence).font(.stoep(.caption)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Data sources")
            } footer: {
                Text("Stoep only reads the address from a shared link. It never loads or stores the listing itself.")
            }

            Section("Disclaimer") {
                Text("Stoep combines public data to give you a first impression of a home. Values are indicative, not a valuation, and data can be incomplete or out of date. Always check with a surveyor, estate agent or notary before you make an offer.")
                    .font(.stoep(.callout))
            }

            Section {
                Link("Terms of Use", destination: Legal.termsURL)
                Link("Privacy Policy", destination: Legal.privacyURL)
            } footer: {
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
            }
        }
        .navigationTitle(Text("About"))
        .manageSubscriptionsSheet(isPresented: $showsManageSubscription, subscriptionGroupID: SubscriptionStore.groupID)
    }
}

enum Legal {
    static let termsURL = URL(string: "https://stoep.app/terms")!
    static let privacyURL = URL(string: "https://stoep.app/privacy")!
}

struct DataSource: Identifiable {
    let name: String
    let feeds: LocalizedStringKey
    /// Licence notices are shown as published, in Dutch or English.
    let licence: String

    var id: String { name }

    static let all: [DataSource] = [
        DataSource(name: "PDOK Locatieserver", feeds: "Address search and coordinates", licence: "© PDOK, CC0 1.0"),
        DataSource(name: "Kadaster BAG", feeds: "Build year, living area, use", licence: "© Kadaster, CC0 1.0"),
        DataSource(name: "EP-Online (RVO)", feeds: "Energy labels", licence: "© RVO, CC0 1.0"),
        DataSource(name: "CBS Kerncijfers wijken en buurten", feeds: "Neighbourhood figures", licence: "© CBS, CC BY 4.0"),
        DataSource(name: "Leefbaarometer", feeds: "Liveability score", licence: "© Ministerie van BZK, CC BY 4.0"),
        DataSource(name: "Klimaateffectatlas", feeds: "Flood, heat and foundation risk", licence: "© Klimaateffectatlas, CC BY 4.0"),
        DataSource(name: "Atlas Leefomgeving (RIVM)", feeds: "Noise and air quality", licence: "© RIVM, CC BY 4.0"),
        DataSource(name: "RCE Monumentenregister", feeds: "Monument status", licence: "© Rijksdienst voor het Cultureel Erfgoed, CC0 1.0"),
        DataSource(name: "Gemeente Amsterdam", feeds: "Erfpacht areas", licence: "© Gemeente Amsterdam, CC BY 4.0"),
        DataSource(name: "Mapbox", feeds: "Base map and places", licence: "© Mapbox, © OpenStreetMap contributors"),
    ]
}
