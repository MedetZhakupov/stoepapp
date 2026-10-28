import SwiftUI

/// Five round layer buttons with the selected one centred, on an endless strip: changing layer slides the strip, so
/// buttons leave off one edge and the next ones slide in from the other instead of jumping across.
/// Swipe or tap to change layer; tapping a button two places away slides two steps.
struct LayerCarousel: View {
    let selection: MapDataLayer
    let select: (MapDataLayer) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Unbounded position on the strip; the selected layer is `order[position mod 5]`.
    @State private var position: Int

    static let order: [MapDataLayer] = [.flood, .noise, .sunlight, .liveability, .nearby]
    /// The five visible buttons (44 + 56 + 64 + 56 + 44) and their gaps.
    private static let visibleWidth: CGFloat = 264 + 4 * 14

    init(selection: MapDataLayer, select: @escaping (MapDataLayer) -> Void) {
        self.selection = selection
        self.select = select
        _position = State(initialValue: Self.order.firstIndex(of: selection) ?? 0)
    }

    var body: some View {
        VStack(spacing: 8) {
            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    // Identified by strip position, not layer, so a slide moves every button the same way. The
                    // outermost two sit just outside the visible row, ready to slide in.
                    ForEach(position - 3...position + 3, id: \.self) { slot in
                        button(for: Self.layer(offsetBy: slot, from: Self.order[0]), offset: slot - position)
                    }
                }
                .fixedSize()
            }
            // Narrower than the strip, which overflows evenly on both sides without pushing the layout wider.
            .frame(width: Self.visibleWidth, height: 64)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 20).onEnded { value in
                    if value.translation.width < -40 { step(1) }
                    if value.translation.width > 40 { step(-1) }
                }
            )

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
        .onChange(of: selection) {
            // Slide the short way round to whatever was selected, here or elsewhere.
            let delta = Self.shortestStep(from: Self.layer(offsetBy: position, from: Self.order[0]), to: selection)
            guard delta != 0 else { return }
            withAnimation(reduceMotion ? nil : .snappy) { position += delta }
        }
    }

    @ViewBuilder
    private func button(for layer: MapDataLayer, offset: Int) -> some View {
        let distance = abs(offset)
        let size: CGFloat = distance == 0 ? 64 : distance == 1 ? 56 : 44
        Button {
            select(layer)
        } label: {
            Image(systemName: layer.systemImage)
                .font(.system(size: distance == 0 ? 24 : distance == 1 ? 20 : 16, weight: .semibold))
                .foregroundStyle(distance == 0 ? Color.stoepOnAccent : .stoepInk)
                .frame(width: size, height: size)
                // Always there and only faded, so the disc grows in with the button as it slides to the centre
                // instead of popping in when it arrives.
                .background {
                    Circle().fill(.stoepAccent).opacity(distance == 0 ? 1 : 0)
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        // Glass stays on through the centre (the disc covers it) so it never switches off mid-slide. The two off
        // the row are invisible and without glass, since the container draws glass whatever the opacity.
        .modifier(CarouselGlass(isEnabled: distance <= 2))
        .opacity(distance == 2 ? 0.45 : distance > 2 ? 0 : 1)
        .allowsHitTesting(distance <= 2)
        .accessibilityHidden(distance > 2)
        .accessibilityLabel(layer.title)
        .accessibilityAddTraits(distance == 0 ? [.isButton, .isSelected] : .isButton)
    }

    private func step(_ delta: Int) {
        select(Self.layer(offsetBy: delta, from: selection))
    }

    static func layer(offsetBy offset: Int, from layer: MapDataLayer) -> MapDataLayer {
        let index = order.firstIndex(of: layer) ?? 0
        return order[((index + offset) % order.count + order.count) % order.count]
    }

    /// The step from one layer to another going the short way round: -2...2 for five layers.
    static func shortestStep(from: MapDataLayer, to: MapDataLayer) -> Int {
        let count = order.count
        let raw = ((order.firstIndex(of: to) ?? 0) - (order.firstIndex(of: from) ?? 0) + count) % count
        return raw > count / 2 ? raw - count : raw
    }
}

/// Glass on the carousel buttons in the row; the selected one has a solid accent disc over it.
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
