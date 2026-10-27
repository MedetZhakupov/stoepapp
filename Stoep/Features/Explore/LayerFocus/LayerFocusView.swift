import CoreLocation
import SwiftUI

/// Full-screen view of one data layer: the map with its overlay, a solid focus card and the layer carousel.
/// Close goes back to the property at the detent it had.
struct LayerFocusView: View {
    let model: ExploreModel
    let layer: MapDataLayer

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var containerHeight: CGFloat = 800

    private var report: Report? { model.currentReport }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 12)
            VStack(spacing: 14) {
                LayerFocusCard(layer: layer, report: report, coordinate: coordinate, map: model.map, maxHeight: max(containerHeight / 2, 240))
                    .id(layer)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
                LayerCarousel(selection: layer) { model.openLayer($0) }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .background(alignment: .bottom) {
            // Soft scrim so the carousel reads over the map. One gradient from well above the carousel down to the
            // physical bottom edge, so there's no hard line at the home-indicator area.
            LinearGradient(
                stops: [
                    .init(color: .stoepBackground.opacity(0), location: 0),
                    .init(color: .stoepBackground.opacity(0.6), location: 0.55),
                    .init(color: .stoepBackground.opacity(0.85), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 260)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .snappy, value: layer)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { containerHeight = $0 }
    }

    private var coordinate: CLLocationCoordinate2D {
        model.propertyCoordinate ?? model.map.camera.center
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                model.closeLayerFocus()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.stoepInk)
                    .frame(width: 48, height: 48)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel(Text("Close"))

            VStack(spacing: 2) {
                Text(verbatim: report?.address.line1 ?? "")
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepInk)
                    .lineLimit(1)
                Text("Approximate address")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.stoepInkSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            MapControls(map: model.map, controls: [.dimension, .recenter, .zoom], homeCamera: ExploreModel.focusCamera(for: layer, at: coordinate))
        }
        .padding(.horizontal, 16)
    }
}

/// The solid card for the focused layer.
struct LayerFocusCard: View {
    let layer: MapDataLayer
    let report: Report?
    let coordinate: CLLocationCoordinate2D
    let map: MapState
    /// Taller content scrolls inside the card (half the screen at large text sizes).
    var maxHeight: CGFloat

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(contentHeight, maxHeight))
        .background {
            RoundedRectangle(cornerRadius: StoepRadius.focusCard)
                .fill(.stoepSurface)
                .stoepFloatingShadow(y: 10)
        }
        .clipShape(.rect(cornerRadius: StoepRadius.focusCard))
    }

    private var content: some View {
        Group {
            switch layer {
            case .flood: FloodLayerCard(report: report)
            case .noise: NoiseLayerCard(report: report, map: map)
            case .sunlight: SunlightLayerCard(coordinate: coordinate, map: map)
            case .liveability: LiveabilityLayerCard(report: report)
            case .nearby: NearbyLayerCard(report: report)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
