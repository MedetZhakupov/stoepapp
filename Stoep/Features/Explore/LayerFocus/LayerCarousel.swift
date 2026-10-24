import SwiftUI

/// Five round layer buttons with the selected one centred. Swipe or tap to change layer; the order is cyclic.
struct LayerCarousel: View {
    let selection: MapDataLayer
    let select: (MapDataLayer) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let order: [MapDataLayer] = [.flood, .noise, .sunlight, .liveability, .nearby]

    var body: some View {
        VStack(spacing: 8) {
            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    // Identified by layer, so changing the selection slides the row.
                    ForEach(Array((-2...2).map { (offset: $0, layer: Self.layer(offsetBy: $0, from: selection)) }), id: \.layer) { item in
                        button(for: item.layer, offset: item.offset)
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
    private func button(for layer: MapDataLayer, offset: Int) -> some View {
        let size: CGFloat = offset == 0 ? 64 : abs(offset) == 1 ? 56 : 44
        Button {
            select(layer)
        } label: {
            Image(systemName: layer.systemImage)
                .font(.system(size: offset == 0 ? 24 : abs(offset) == 1 ? 20 : 16, weight: .semibold))
                .foregroundStyle(offset == 0 ? Color.stoepOnAccent : .stoepInk)
                .frame(width: size, height: size)
                .background {
                    if offset == 0 {
                        Circle().fill(.stoepAccent)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .modifier(CarouselGlass(isEnabled: offset != 0))
        .opacity(abs(offset) == 2 ? 0.45 : 1)
        .accessibilityLabel(layer.title)
        .accessibilityAddTraits(offset == 0 ? [.isButton, .isSelected] : .isButton)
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
