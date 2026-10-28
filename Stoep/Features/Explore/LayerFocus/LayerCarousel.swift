import SwiftUI

/// Five round layer buttons in a fixed order; the selected one gets the accent disc, which slides to the layer tapped.
/// The buttons never move, so tapping one doesn't reshuffle the row. Swiping steps through the layers, wrapping at the ends.
struct LayerCarousel: View {
    let selection: MapDataLayer
    let select: (MapDataLayer) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionDisc

    static let order: [MapDataLayer] = [.flood, .noise, .sunlight, .liveability, .nearby]

    var body: some View {
        VStack(spacing: 8) {
            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    ForEach(Self.order, id: \.self) { layer in
                        button(for: layer)
                    }
                }
            }
            .frame(height: 64)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 20).onEnded { value in
                    if value.translation.width < -40 { step(1) }
                    if value.translation.width > 40 { step(-1) }
                }
            )
            .animation(reduceMotion ? nil : .snappy, value: selection)

            Text(selection.title)
                .font(.stoep(.headline))
                .foregroundStyle(.stoepInk)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    @ViewBuilder
    private func button(for layer: MapDataLayer) -> some View {
        let isSelected = layer == selection
        Button {
            select(layer)
        } label: {
            Image(systemName: layer.systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isSelected ? Color.stoepOnAccent : .stoepInk)
                .frame(width: 56, height: 56)
                .background {
                    if isSelected {
                        Circle().fill(.stoepAccent)
                            .matchedGeometryEffect(id: "selection", in: selectionDisc)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .modifier(CarouselGlass(isEnabled: !isSelected))
        .accessibilityLabel(layer.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func step(_ delta: Int) {
        select(Self.layer(offsetBy: delta, from: selection))
    }

    static func layer(offsetBy offset: Int, from layer: MapDataLayer) -> MapDataLayer {
        let index = order.firstIndex(of: layer) ?? 0
        return order[((index + offset) % order.count + order.count) % order.count]
    }
}

/// Glass on the unselected carousel buttons; the selected one is a solid accent disc.
private struct CarouselGlass: ViewModifier {
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.glassEffect(.regular.interactive(), in: .circle)
        } else {
            content
        }
    }
}
