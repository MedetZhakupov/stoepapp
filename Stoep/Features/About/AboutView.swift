import SwiftUI

struct AboutView: View {
    @AppStorage("onboardingDone") private var onboardingDone = true
    @Environment(\.openURL) private var openURL
    @Environment(PassStore.self) private var pass
    @State private var showsPassSheet = false
    @State private var restoreMessage: LocalizedStringKey?

    var body: some View {
        List {
            Section {
                actionRow("Stoep Pass") { showsPassSheet = true }
                actionRow("Restore Purchases") { Task { await restore() } }
                actionRow("Replay onboarding") { onboardingDone = false }
                actionRow("Language") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } footer: {
                if let restoreMessage {
                    Text(restoreMessage)
                        .font(.stoep(.footnote))
                        .foregroundStyle(.stoepInkSecondary)
                }
            }
            .listRowBackground(Color.stoepSurface)

            Section {
                ForEach(DataSource.all) { source in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: source.name).font(.stoep(.headline)).foregroundStyle(.stoepInk)
                        Text(source.feeds).font(.stoep(.subheadline)).foregroundStyle(.stoepInk)
                        Text(verbatim: source.licence).font(.stoep(.caption)).foregroundStyle(.stoepInkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                sectionHeader("Data sources")
            } footer: {
                Text("Stoep only reads the address from a shared link. It never loads or stores the listing itself.")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.stoepInkSecondary)
            }
            .listRowBackground(Color.stoepSurface)

            Section {
                Text("Stoep combines public data to give you a first impression of a home. Values are indicative, not a valuation, and data can be incomplete or out of date. Always check with a surveyor, estate agent or notary before you make an offer.")
                    .font(.stoep(.callout))
                    .foregroundStyle(.stoepInk)
            } header: {
                sectionHeader("Disclaimer")
            }
            .listRowBackground(Color.stoepSurface)

            Section {
                Link(destination: Legal.termsURL) { actionLabel("Terms of Use") }
                Link(destination: Legal.privacyURL) { actionLabel("Privacy Policy") }
            } footer: {
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.stoepInkSecondary)
            }
            .listRowBackground(Color.stoepSurface)
        }
        .listRowSeparatorTint(.stoepSeparator)
        .scrollContentBackground(.hidden)
        .background(.stoepGroupedBackground)
        .navigationTitle(Text("About"))
        .sheet(isPresented: $showsPassSheet) {
            PassSheet(source: .about) { showsPassSheet = false }
        }
    }

    private func restore() async {
        do {
            try await pass.restore()
            restoreMessage = pass.isActive ? "Your Stoep Pass is restored." : "No Stoep Pass found for this Apple Account."
        } catch {
            restoreMessage = "Couldn't reach the App Store. Try again in a moment."
        }
    }

    private func actionRow(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { actionLabel(title) }
    }

    private func actionLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.stoep(.body))
            .foregroundStyle(.stoepAccentText)
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .textCase(.uppercase)
            .font(.stoep(.caption))
            .foregroundStyle(.stoepInkSecondary)
    }
}

enum Legal {
    /// Served from `docs/legal` by GitHub Pages (Settings → Pages → `main` / `docs`). Move to a custom domain later by changing `base`.
    private static let base = "https://medetzhakupov.github.io/stoepapp/legal/"
    private static let isDutch = Locale.current.language.languageCode?.identifier == "nl"

    static let termsURL = URL(string: base + (isDutch ? "terms-nl.html" : "terms.html"))!
    static let privacyURL = URL(string: base + (isDutch ? "privacy-nl.html" : "privacy.html"))!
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
        DataSource(name: "DUO Open Onderwijsdata", feeds: "School locations", licence: "© DUO, CC BY 4.0"),
        DataSource(name: "Politie, geregistreerde misdrijven", feeds: "Registered crime", licence: "© Politie, CC BY 4.0"),
        DataSource(name: "Leefbaarometer", feeds: "Liveability score", licence: "© Ministerie van BZK, CC0 1.0"),
        DataSource(name: "Rijkswaterstaat flood maps (ROR)", feeds: "Flood depth", licence: "© Rijkswaterstaat, Public Domain Mark 1.0"),
        DataSource(name: "Atlas Leefomgeving (RIVM)", feeds: "Road traffic noise", licence: "© RIVM, Public Domain Mark 1.0"),
        DataSource(name: "RCE Monumentenregister", feeds: "Monument status", licence: "© Rijksdienst voor het Cultureel Erfgoed, CC0 1.0"),
        DataSource(name: "Gemeente Amsterdam", feeds: "Erfpacht areas", licence: "© Gemeente Amsterdam, CC BY 4.0"),
        DataSource(name: "Mapbox", feeds: "Base map and places", licence: "© Mapbox, © OpenStreetMap contributors"),
    ]
}
