import SwiftData
import SwiftUI

struct SavedView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedHome.savedAt, order: .reverse) private var homes: [SavedHome]
    @State private var showsPassSheet = false

    var body: some View {
        NavigationStack {
            Group {
                if homes.isEmpty {
                    VStack(spacing: 0) {
                        PassStatusCard { showsPassSheet = true }
                            .padding(16)
                            .background(.stoepSurface, in: .rect(cornerRadius: StoepRadius.card))
                            .padding(16)
                        emptyState
                    }
                } else {
                    List {
                        Section {
                            PassStatusCard { showsPassSheet = true }
                                .listRowBackground(Color.stoepSurface)
                        }
                        Section {
                            ForEach(homes) { home in
                                Button {
                                    app.selectedTab = .explore
                                    app.explore.openReport(bagId: home.bagId, coordinate: .init(latitude: home.lat, longitude: home.lon), sourceURL: home.sourceURL)
                                } label: {
                                    SavedHomeRow(home: home)
                                }
                                .listRowBackground(Color.stoepSurface)
                                .listRowSeparatorTint(.stoepSeparator)
                            }
                            .onDelete(perform: delete)
                        } footer: {
                            Text("\(homes.count) homes")
                                .font(.stoep(.footnote))
                                .foregroundStyle(.stoepInkSecondary)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.stoepGroupedBackground)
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
            .sheet(isPresented: $showsPassSheet) {
                PassSheet(source: .saved) { showsPassSheet = false }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("No saved homes yet")
                    .font(.stoep(.section))
                    .foregroundStyle(.stoepInk)
            } icon: {
                Image(systemName: "heart")
                    .foregroundStyle(.stoepAccentText)
            }
        } description: {
            Text("Share a listing to Stoep or paste a link, then tap Save on the report.")
                .font(.stoep(.subheadline))
                .foregroundStyle(.stoepInkSecondary)
        } actions: {
            PasteButton(payloadType: String.self) { strings in
                guard let text = strings.first else { return }
                Task { @MainActor in
                    app.selectedTab = .explore
                    app.explore.openPasted(text)
                }
            }
            .tint(.stoepAccent)
            .buttonBorderShape(.capsule)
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
            MapThumbnail(bagId: home.bagId, coordinate: .init(latitude: home.lat, longitude: home.lon))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: home.nickname ?? home.addressLine1)
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepInk)
                Text(verbatim: home.nickname == nil ? home.city : "\(home.addressLine1), \(home.city)")
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
                if let low = home.estimateLow, let high = home.estimateHigh {
                    ValueRangeText(low: low, high: high)
                        .font(.stoep(.subheadline, weight: .semibold))
                        .foregroundStyle(.stoepAccentText)
                }
            }
            Spacer(minLength: 8)
            if let label = home.energyLabel {
                EnergyLabelBadge(label: label)
            }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
