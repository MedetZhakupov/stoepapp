import SwiftUI

/// Floating glass controls: data layers (morphing picker), 2D/3D and recenter.
struct MapControls: View {
    let map: MapState
    var homeCamera: MapCamera
    /// Layers are part of Stoep Pro.
    var requestPaywall: () -> Void

    @Environment(SubscriptionStore.self) private var subscriptions
    @State private var showsLayers = false
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(alignment: .trailing, spacing: 12) {
                if showsLayers {
                    layerPicker
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                        .glassEffectID("layers", in: glass)
                } else {
                    controlButton("square.3.layers.3d", label: "Map layers") {
                        withAnimation { showsLayers = true }
                    }
                    .glassEffectID("layers", in: glass)
                }

                controlButton(map.is3D ? "view.2d" : "view.3d", label: map.is3D ? "Switch to 2D" : "Switch to 3D") {
                    map.setIs3D(!map.is3D)
                }

                controlButton("location", label: "Recenter") {
                    map.move(to: homeCamera)
                }
            }
        }
    }

    private var layerPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Layers").font(.stoep(.headline))
                Spacer()
                Button {
                    withAnimation { showsLayers = false }
                } label: {
                    Image(systemName: "xmark")
                        .frame(minWidth: 32, minHeight: 32)
                }
                .accessibilityLabel(Text("Close layers"))
            }
            ForEach(MapDataLayer.allCases) { layer in
                if layer.opensExplorer {
                    Button {
                        guard subscriptions.isPro else {
                            requestPaywall()
                            return
                        }
                        withAnimation { showsLayers = false }
                        map.openExplorer(for: layer)
                    } label: {
                        Label(layer.title, systemImage: layer.systemImage)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 6)
                } else {
                    Toggle(isOn: binding(for: layer)) {
                        Label(layer.title, systemImage: layer.systemImage)
                    }
                    .toggleStyle(.button)
                    .buttonStyle(.plain)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(map.activeLayers.contains(layer) ? Color.accentColor : .primary)
                    .accessibilityValue(Text(map.activeLayers.contains(layer) ? "On" : "Off"))
                }
            }
        }
        .padding(14)
        .frame(width: 230)
    }

    private func binding(for layer: MapDataLayer) -> Binding<Bool> {
        Binding(
            get: { map.activeLayers.contains(layer) },
            set: { isOn in
                guard subscriptions.isPro else {
                    requestPaywall()
                    return
                }
                if isOn { map.activeLayers.insert(layer) } else { map.activeLayers.remove(layer) }
            }
        )
    }

    private func controlButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(width: 48, height: 48)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text(label))
    }
}
