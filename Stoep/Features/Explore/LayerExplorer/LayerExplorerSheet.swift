import CoreLocation
import SwiftUI

/// Replaces the report sheet with a focused view of one map layer — flood, noise or sunlight —
/// opened from the "Map layers" button in `MapControls`.
struct LayerExplorerSheet: View {
    @Bindable var map: MapState
    var report: Report?
    var coordinate: CLLocationCoordinate2D

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if let layer = map.focusedLayer {
                LayerDetailCard(layer: layer, report: report, coordinate: coordinate, map: map)
                    .id(layer)
                    .transition(.opacity)
            }
            LayerBar(map: map)
        }
        .padding(20)
        .animation(.snappy, value: map.focusedLayer)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: report?.address.line1 ?? "Map location")
                    .font(.stoep(.section))
                Text(report != nil ? "Approximate address" : "Approximate location")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                map.closeExplorer()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel(Text("Close"))
        }
    }
}

/// Icon row for switching between layers inside the explorer sheet.
struct LayerBar: View {
    @Bindable var map: MapState

    private let layers: [MapDataLayer] = [.flood, .noise, .sunlight]

    var body: some View {
        HStack(spacing: 16) {
            ForEach(layers) { layer in
                let isFocused = map.focusedLayer == layer
                Button {
                    map.openExplorer(for: layer)
                } label: {
                    Image(systemName: layer.systemImage)
                        .font(.title3)
                        .frame(width: 48, height: 48)
                        .foregroundStyle(isFocused ? Color(.systemBackground) : .primary)
                        .background(isFocused ? Color.primary : Color.primary.opacity(0.08), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layer.title)
                .accessibilityAddTraits(isFocused ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

private struct LayerDetailCard: View {
    let layer: MapDataLayer
    let report: Report?
    let coordinate: CLLocationCoordinate2D
    @Bindable var map: MapState

    var body: some View {
        switch layer {
        case .flood: FloodLayerCard(report: report)
        case .noise: NoiseLayerCard(report: report, map: map)
        case .sunlight: SunlightLayerCard(coordinate: coordinate, map: map)
        case .liveability, .nearby: EmptyView()
        }
    }
}
