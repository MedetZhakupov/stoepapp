import SwiftData
import SwiftUI

/// One map, three modes: Find, Property (the report sheet) and Layer focus.
struct ExploreView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedHome.savedAt, order: .reverse) private var savedHomes: [SavedHome]

    private var model: ExploreModel { app.explore }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ZStack {
                StoepMap(state: model.map)

                if model.mode == .find {
                    // Dim the city behind Find.
                    Color.stoepBackground.opacity(0.3)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }

                switch model.mode {
                case .find:
                    FindView(model: model)
                        .transition(.opacity)
                case .property:
                    propertyOverlay
                        .transition(.opacity)
                case .layerFocus(let layer):
                    LayerFocusView(model: model, layer: layer)
                        .transition(.opacity)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .toolbar(model.mode == .find ? .visible : .hidden, for: .tabBar)
        .sheet(isPresented: propertySheetBinding) {
            ReportSheet(model: model)
                .presentationDetents([.peek, .medium, .large], selection: $model.detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
                .presentationBackground(.stoepSurface)
                .presentationCornerRadius(StoepRadius.sheet)
                .interactiveDismissDisabled()
                // While the sheet is up, search and the paywall present on top of it.
                .exploreModals(model: model, isActive: true)
        }
        .exploreModals(model: model, isActive: !isPropertySheetPresented)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.containerHeight = $0 }
        .onAppear(perform: syncPins)
        .onChange(of: savedHomes.map(\.bagId)) { syncPins() }
        .onChange(of: model.currentReport?.address.bagId) {
            syncPins()
            if let report = model.currentReport {
                RecentHome.record(report, in: modelContext)
            }
        }
        .onAppear {
            model.map.onPinTap = { pin in model.openReport(bagId: pin.id, coordinate: pin.coordinate) }
        }
    }

    private var propertyOverlay: some View {
        HStack(alignment: .top, spacing: 10) {
            AddressChip(address: model.chipText) {
                model.beginSearch(prefill: model.chipText)
            } clear: {
                model.clearProperty()
            }
            MapControls(map: model.map, controls: [.layers, .dimension]) {
                model.openLayer(.sunlight)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var isPropertySheetPresented: Bool {
        model.mode == .property && model.sheet != nil
    }

    /// The sheet follows the mode; the user leaves it with the address chip, not by swiping it away.
    private var propertySheetBinding: Binding<Bool> {
        let isPresented = isPropertySheetPresented
        return Binding(get: { isPresented }, set: { _ in })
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

private extension View {
    /// Search and the paywall. Attached to Explore and to the property sheet; only the topmost one is active.
    func exploreModals(model: ExploreModel, isActive: Bool) -> some View {
        modifier(ExploreModals(model: model, isActive: isActive))
    }
}

private struct ExploreModals: ViewModifier {
    @Bindable var model: ExploreModel
    let isActive: Bool

    func body(content: Content) -> some View {
        // Read here, not only inside the bindings, so Observation re-renders when they change.
        let isSearching = isActive && model.isSearching
        let isPaywallPresented = isActive && model.isPaywallPresented
        content
            .sheet(isPresented: binding(isSearching, \.isSearching)) {
                SearchView(model: model)
                    .presentationBackground(.stoepSurface)
            }
            .sheet(isPresented: binding(isPaywallPresented, \.isPaywallPresented), onDismiss: model.paywallDismissed) {
                PaywallView { model.isPaywallPresented = false }
            }
    }

    private func binding(_ value: Bool, _ keyPath: ReferenceWritableKeyPath<ExploreModel, Bool>) -> Binding<Bool> {
        Binding(get: { value }, set: { model[keyPath: keyPath] = $0 })
    }
}
