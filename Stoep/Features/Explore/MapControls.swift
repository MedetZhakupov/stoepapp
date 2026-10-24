import SwiftUI

/// Floating glass map controls in one `GlassEffectContainer`. Property mode shows Map layers and 2D/3D;
/// layer focus shows 2D/3D, Recenter and a zoom pair.
struct MapControls: View {
    enum Control: Hashable {
        case layers, dimension, recenter, zoom
    }

    let map: MapState
    var controls: [Control]
    var homeCamera: MapCamera?
    var openLayers: () -> Void = {}

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                ForEach(controls, id: \.self) { control in
                    switch control {
                    case .layers:
                        iconButton("square.3.layers.3d", label: "Map layers", action: openLayers)
                    case .dimension:
                        Button {
                            map.setIs3D(!map.is3D)
                        } label: {
                            // Shows the mode a tap switches to.
                            Text(verbatim: map.is3D ? "2D" : "3D")
                                .font(.stoep(.headline))
                                .foregroundStyle(.stoepInk)
                                .frame(width: 48, height: 48)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .accessibilityLabel(map.is3D ? Text("Switch to 2D") : Text("Switch to 3D"))
                    case .recenter:
                        iconButton("location", label: "Recenter") {
                            if let homeCamera { map.move(to: homeCamera) }
                        }
                    case .zoom:
                        VStack(spacing: 0) {
                            zoomButton("plus", label: "Zoom in", delta: 1)
                            Divider().frame(width: 28).overlay(Color.stoepSeparator)
                            zoomButton("minus", label: "Zoom out", delta: -1)
                        }
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                }
            }
        }
        // Fixed 48 pt glass circles: icons and "2D" stop growing past the largest standard size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func iconButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.stoepInk)
                .frame(width: 48, height: 48)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text(label))
    }

    private func zoomButton(_ systemImage: String, label: LocalizedStringKey, delta: Double) -> some View {
        Button {
            map.zoom(by: delta)
        } label: {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.stoepInk)
                .frame(width: 48, height: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
