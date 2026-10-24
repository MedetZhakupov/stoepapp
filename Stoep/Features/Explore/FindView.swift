import SwiftData
import SwiftUI

/// The search-first start screen: the city dimmed behind a title and a panel with search, paste and recents.
struct FindView: View {
    let model: ExploreModel

    @Query(sort: \RecentHome.openedAt, order: .reverse) private var recents: [RecentHome]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // At the largest sizes the title and panel don't fit over the map, so everything scrolls together.
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    panelContent
                        .background(.stoepSurface, in: .rect(cornerRadius: StoepRadius.sheet))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(Color.stoepBackground.opacity(0.85).ignoresSafeArea())
        } else {
            standardLayout
        }
    }

    private var standardLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 8)
            Spacer(minLength: 16)
            panel
        }
        .background(alignment: .top) {
            // Soft halo so the title reads over the map.
            LinearGradient(
                stops: [.init(color: .stoepBackground.opacity(0.9), location: 0), .init(color: .stoepBackground.opacity(0), location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 280)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "Stoep")
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepAccentText)
                Text("Which home?")
                    .stoepFont(.display)
                    .foregroundStyle(.stoepInk)
                    .accessibilityAddTraits(.isHeader)
                Text("A report and a 3D map for any Dutch address.")
                    .font(.stoep(.callout))
                    .foregroundStyle(.stoepInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 12)
            }
            if APIEnvironment.usesSampleData {
                SampleDataBadge()
            }
        }
    }

    private var panel: some View {
        ScrollView {
            panelContent
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical, alignment: .bottom) { height, _ in height * 0.52 }
        .background {
            RoundedRectangle(cornerRadius: StoepRadius.sheet)
                .fill(.stoepSurface)
                .stoepFloatingShadow()
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var panelContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                model.beginSearch()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                    Text("Search an address")
                    Spacer(minLength: 0)
                }
                .font(.stoep(.body))
                .foregroundStyle(.stoepInkSecondary)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(.stoepTile, in: .capsule)
            }
            .buttonStyle(.plain)

            PasteLinkButton(style: .prominent) { model.openPasted($0) }

            Text("Or share a listing to Stoep from your browser.")
                .font(.stoep(.footnote))
                .foregroundStyle(.stoepInkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            if !recents.isEmpty {
                recentSection
            }
        }
        .padding(20)
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recent")
                .font(.stoep(.headline))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 6)
            ForEach(Array(recents.prefix(3).enumerated()), id: \.element.bagId) { index, home in
                if index > 0 {
                    Divider().overlay(Color.stoepSeparator).padding(.leading, 52)
                }
                Button {
                    model.openReport(bagId: home.bagId, coordinate: .init(latitude: home.lat, longitude: home.lon), sourceURL: home.sourceURL)
                } label: {
                    RecentHomeRow(home: home)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct RecentHomeRow: View {
    let home: RecentHome

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "house.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.stoepAccentText)
                .frame(width: 40, height: 40)
                .background(.stoepAccentTint, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: home.addressLine1)
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInk)
                Text(verbatim: [home.neighbourhood, home.city].compactMap { $0 }.joined(separator: ", "))
                    .font(.stoep(.footnote))
                    .foregroundStyle(.stoepInkSecondary)
            }
            Spacer(minLength: 8)
            if let label = home.energyLabel {
                EnergyLabelBadge(label: label)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.stoepInkTertiary)
        }
        .padding(.vertical, 8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Paste a listing link". Reads the clipboard only when tapped, so iOS asks for paste permission only then.
struct PasteLinkButton: View {
    enum Style { case prominent, row }

    var style: Style
    let paste: (String) -> Void

    var body: some View {
        Button {
            if let text = UIPasteboard.general.string, !text.isEmpty {
                paste(text)
            }
        } label: {
            switch style {
            case .prominent:
                Label("Paste a listing link", systemImage: "doc.on.clipboard")
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepOnAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(.stoepAccent, in: .capsule)
            case .row:
                Label("Paste a listing link", systemImage: "doc.on.clipboard")
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepAccentText)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(.stoepAccentTint, in: .rect(cornerRadius: StoepRadius.tile))
            }
        }
        .buttonStyle(.plain)
    }
}

struct SampleDataBadge: View {
    var body: some View {
        Label("Sample data", systemImage: "testtube.2")
            .font(.stoep(.caption))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .accessibilityHint(Text("No backend is configured. Reports come from bundled sample data."))
    }
}
