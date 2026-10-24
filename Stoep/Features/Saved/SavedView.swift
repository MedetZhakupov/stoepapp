import SwiftData
import SwiftUI

struct SavedView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedHome.savedAt, order: .reverse) private var homes: [SavedHome]

    var body: some View {
        NavigationStack {
            Group {
                if homes.isEmpty {
                    ContentUnavailableView {
                        Label("No saved homes yet", systemImage: "heart")
                    } description: {
                        Text("Share a listing to Stoep or paste a link, then tap Save on the report.")
                    } actions: {
                        PasteButton(payloadType: String.self) { strings in
                            guard let text = strings.first else { return }
                            Task { @MainActor in
                                app.selectedTab = .explore
                                app.explore.openPasted(text)
                            }
                        }
                    }
                } else {
                    List {
                        Section {
                            ForEach(homes) { home in
                                Button {
                                    app.selectedTab = .explore
                                    app.explore.openReport(bagId: home.bagId, coordinate: .init(latitude: home.lat, longitude: home.lon), sourceURL: home.sourceURL)
                                } label: {
                                    SavedHomeRow(home: home)
                                }
                                .foregroundStyle(.primary)
                            }
                            .onDelete(perform: delete)
                        } footer: {
                            Text("\(homes.count) homes")
                        }
                    }
                }
            }
            .navigationTitle(Text("Saved"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About", systemImage: "info.circle")
                    }
                }
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(homes[index])
        }
    }
}

struct SavedHomeRow: View {
    let home: SavedHome

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: home.nickname ?? home.addressLine1)
                    .font(.stoep(.headline))
                Text(verbatim: home.nickname == nil ? home.city : "\(home.addressLine1), \(home.city)")
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.secondary)
                if let low = home.estimateLow, let high = home.estimateHigh {
                    ValueRangeText(low: low, high: high)
                        .font(.stoep(.subheadline, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            Spacer()
            if let label = home.energyLabel {
                EnergyLabelBadge(label: label)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
