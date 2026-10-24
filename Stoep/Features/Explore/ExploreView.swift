import SwiftData
import SwiftUI

struct ExploreView: View {
    @Environment(AppModel.self) private var app
    @Environment(SubscriptionStore.self) private var subscriptions
    @Query(sort: \SavedHome.savedAt, order: .reverse) private var savedHomes: [SavedHome]

    private var model: ExploreModel { app.explore }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            StoepMap(state: model.map)
                .overlay(alignment: .topTrailing) {
                    MapControls(map: model.map, homeCamera: homeCamera) {
                        model.isPaywallPresented = true
                    }
                    .padding(.trailing, 12)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        PasteButton(payloadType: String.self) { strings in
                            guard let text = strings.first else { return }
                            Task { @MainActor in model.openPasted(text) }
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(Text("Paste link"))
                    }
                    if APIEnvironment.usesSampleData {
                        ToolbarItem(placement: .topBarTrailing) {
                            SampleDataBadge()
                        }
                        .sharedBackgroundVisibility(.hidden)
                    }
                }
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .searchable(text: $model.searchText, isPresented: $model.isSearching, prompt: Text("Search an address"))
                .searchSuggestions { suggestionList }
                .onSubmit(of: .search) { model.submitSearch(model.searchText) }
                .task(id: model.searchText) { await model.loadSuggestions() }
        }
        .sheet(isPresented: sheetBinding, onDismiss: model.dismissSheet) {
            ReportSheet(model: model)
                .presentationDetents([.peek, .medium, .large], selection: $model.detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
                .presentationBackground(.stoepSurface)
                .presentationCornerRadius(StoepRadius.sheet)
        }
        .sheet(isPresented: $model.isPaywallPresented, onDismiss: model.paywallDismissed) {
            PaywallView { model.isPaywallPresented = false }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.containerHeight = $0 }
        .onAppear(perform: syncPins)
        .onChange(of: savedHomes.map(\.bagId)) { syncPins() }
        .onChange(of: model.currentReport?.address.bagId) { syncPins() }
        .onAppear {
            model.map.onPinTap = { pin in model.openReport(bagId: pin.id) }
        }
    }

    @ViewBuilder
    private var suggestionList: some View {
        if model.searchText.isEmpty {
            PasteButton(payloadType: String.self) { strings in
                guard let text = strings.first else { return }
                Task { @MainActor in model.openPasted(text) }
            }
        }
        ForEach(model.suggestions) { candidate in
            Button {
                model.select(candidate)
            } label: {
                Label(candidate.label, systemImage: "mappin.circle")
            }
        }
    }

    private var sheetBinding: Binding<Bool> {
        Binding(
            get: { model.sheet != nil || model.map.isLayerExplorerPresented },
            set: { isPresented in
                guard !isPresented else { return }
                model.map.closeExplorer()
                model.dismissSheet()
            }
        )
    }

    private var homeCamera: MapCamera {
        if let report = model.currentReport {
            return .building(report.address.coordinate)
        }
        return .amsterdam
    }

    private func syncPins() {
        let selected = model.currentReport?.address.bagId
        var pins = savedHomes.map {
            MapPin(id: $0.bagId, coordinate: .init(latitude: $0.lat, longitude: $0.lon), label: $0.addressLine1, isSelected: $0.bagId == selected)
        }
        if let report = model.currentReport, !pins.contains(where: { $0.id == report.address.bagId }) {
            pins.append(MapPin(id: report.address.bagId, coordinate: report.address.coordinate, label: report.address.line1, isSelected: true))
        }
        model.map.pins = pins
    }
}

private struct SampleDataBadge: View {
    var body: some View {
        Label("Sample data", systemImage: "testtube.2")
            .font(.stoep(.caption))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .accessibilityHint(Text("No backend is configured. Reports come from bundled sample data."))
    }
}
