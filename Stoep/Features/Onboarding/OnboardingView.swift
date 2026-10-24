import SwiftUI

/// Four pages around one shared live map, followed by the paywall.
struct OnboardingView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SubscriptionStore.self) private var subscriptions
    @State private var map = MapState()
    @State private var page = 0
    @State private var interactedPages: Set<Int> = []
    @State private var selectedNeighbourhood: OnboardingData.Neighbourhood?
    @State private var riskLayer: RiskLayer = .flood
    @State private var showsSampleReport = false
    @State private var sampleDetent: PresentationDetent = .peek
    @State private var showsPaywall = false

    private let data = OnboardingData.load()
    private let sampleReport = SampleStoepAPI.loadReports().first

    private static let pageCount = 4

    var body: some View {
        ZStack {
            StoepMap(state: map)

            if let neighbourhood = selectedNeighbourhood, page == 1 {
                NeighbourhoodCallout(neighbourhood: neighbourhood)
                    .padding(.top, 70)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.scale.combined(with: .opacity))
            }

            VStack(spacing: 12) {
                if page == 3 {
                    // The panel moves up; the sample report sits at peek with the hint just above it.
                    Spacer().frame(height: 50)
                    panel
                    Spacer()
                    if !interactedPages.contains(page) {
                        HintLabel(text: hint)
                            .transition(.opacity)
                            .padding(.bottom, PresentationDetent.peekHeight + 8)
                    }
                } else {
                    Spacer()
                    if page == 2 {
                        RiskLayerChips(selection: $riskLayer)
                    }
                    if !interactedPages.contains(page) {
                        HintLabel(text: hint)
                            .transition(.opacity)
                    }
                    panel
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            // The panel floats over the live map and has to fit on one screen with the hint and Skip.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .overlay(alignment: .topTrailing) {
            Button("Skip") { presentPaywall() }
                .font(.stoep(.headline))
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .padding(.trailing, 16)
        }
        .animation(.spring, value: page)
        .animation(.default, value: interactedPages)
        .animation(.spring, value: selectedNeighbourhood?.id)
        .task(id: page) { await configure(page: page) }
        .onChange(of: riskLayer) {
            markInteracted(2)
            showRiskLayer()
        }
        .onChange(of: sampleDetent) {
            if sampleDetent != .peek { markInteracted(3) }
        }
        .sheet(isPresented: $showsSampleReport) {
            Group {
                if let sampleReport { ReportView(report: sampleReport, detent: sampleDetent, expand: { sampleDetent = $0 }) }
            }
            .presentationDetents([.peek, .medium], selection: $sampleDetent)
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            .presentationBackground(.stoepSurface)
            .presentationCornerRadius(StoepRadius.sheet)
            .interactiveDismissDisabled()
        }
        .fullScreenCover(isPresented: $showsPaywall) {
            PaywallView {
                showsPaywall = false
                onFinish()
            }
        }
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(headline)
                    .stoepFont(.display)
                    .foregroundStyle(.stoepInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(page)
            .transition(reduceMotion ? .opacity : .push(from: .trailing))

            ViewThatFits(in: .horizontal) {
                HStack {
                    PageDots(count: Self.pageCount, current: page)
                    Spacer()
                    continueButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    PageDots(count: Self.pageCount, current: page)
                    continueButton
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: StoepRadius.panel))
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -50 { next() }
                if value.translation.width > 50, page > 0 { page -= 1 }
            }
        )
        .accessibilityAction(named: Text("Continue")) { next() }
    }

    private var continueButton: some View {
        Button {
            next()
        } label: {
            Text("Continue")
                .font(.stoep(.headline))
                .padding(.horizontal, 8)
        }
        .buttonStyle(.glassProminent)
        .tint(.stoepAccent)
        .controlSize(.large)
    }

    private var headline: LocalizedStringKey {
        switch page {
        case 0: "See any home in 3D"
        case 1: "Know the neighbourhood"
        case 2: "Spot the risks before you bid"
        default: "Share any listing, get the facts"
        }
    }

    private var subtitle: LocalizedStringKey {
        switch page {
        case 0: "Every report starts with the building itself, right on the map."
        case 1: "Liveability, families and incomes for every neighbourhood."
        case 2: "Flood depth, heat and noise, from official Dutch data."
        default: "Share a link from any listing app and get a clear report in seconds."
        }
    }

    private var hint: LocalizedStringKey {
        switch page {
        case 0: "Drag to rotate"
        case 1: "Tap a neighbourhood"
        case 2: "Try a layer"
        default: "Drag the sheet up"
        }
    }

    // MARK: - Pages

    private func next() {
        if page < Self.pageCount - 1 {
            page += 1
        } else {
            presentPaywall()
        }
    }

    private func presentPaywall() {
        showsSampleReport = false
        // Subscribers (e.g. replaying onboarding from About) go straight to Explore.
        if subscriptions.isPro {
            onFinish()
        } else {
            showsPaywall = true
        }
    }

    private func markInteracted(_ page: Int) {
        interactedPages.insert(page)
    }

    private func configure(page: Int) async {
        guard let data else { return }
        let house = data.house.coordinate
        map.onTap = nil
        map.onUserGesture = { markInteracted(page) }
        map.pins = []
        map.highlightedBuilding = nil
        selectedNeighbourhood = nil
        showsSampleReport = false

        switch page {
        case 0:
            map.areas = []
            map.highlightedBuilding = house
            map.move(to: .building(house), transition: .jump)
            await orbit()
        case 1:
            map.areas = data.neighbourhoods.map {
                MapArea(id: $0.code, ring: ring($0.polygon), color: .liveability($0.score))
            }
            map.move(to: MapCamera(center: house, zoom: 14.2, pitch: 35, bearing: 10))
            map.onTap = { coordinate in
                guard let hit = data.neighbourhoods.first(where: { contains(ring($0.polygon), coordinate) }) else { return }
                selectedNeighbourhood = hit
                markInteracted(1)
            }
        case 2:
            showRiskLayer()
            map.move(to: MapCamera(center: house, zoom: 14.6, pitch: 40, bearing: 10))
        default:
            map.areas = []
            map.highlightedBuilding = house
            map.pins = [MapPin(id: data.house.bagId, coordinate: house, label: data.house.name, isSelected: true)]
            map.move(to: MapCamera(center: house, zoom: 17, pitch: 55, bearing: 25))
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 700))
            sampleDetent = .peek
            showsSampleReport = true
        }
    }

    /// Slow orbit around the canal house; stops on the first touch and when the page changes.
    private func orbit() async {
        guard !reduceMotion, let house = data?.house.coordinate else { return }
        var bearing = 20.0
        while !Task.isCancelled && !interactedPages.contains(0) {
            bearing = (bearing + 0.25).truncatingRemainder(dividingBy: 360)
            map.move(to: .building(house, bearing: bearing), transition: .jump)
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    private func showRiskLayer() {
        guard let data else { return }
        let cells: [OnboardingData.Cell]
        let color: (OnboardingData.Cell) -> Color
        switch riskLayer {
        case .flood:
            cells = data.floodCells
            color = { _ in .blue }
        case .heat:
            cells = data.heatCells
            color = { $0.level == .high ? .red : .orange }
        case .noise:
            cells = data.noiseCells
            color = { ($0.db ?? 0) >= 65 ? .purple : .indigo }
        }
        map.areas = cells.enumerated().map { index, cell in
            MapArea(id: "\(riskLayer)-\(index)", ring: ring(cell.polygon), color: color(cell),
                    opacity: riskLayer == .flood ? min(0.25 + (cell.depth ?? 0) * 0.5, 0.7) : 0.45)
        }
    }
}

enum RiskLayer: CaseIterable, Hashable {
    case flood, heat, noise

    var title: LocalizedStringKey {
        switch self {
        case .flood: "Flood"
        case .heat: "Heat"
        case .noise: "Noise"
        }
    }

    var systemImage: String {
        switch self {
        case .flood: "water.waves"
        case .heat: "thermometer.sun"
        case .noise: "speaker.wave.3"
        }
    }
}

private struct RiskLayerChips: View {
    @Binding var selection: RiskLayer

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(RiskLayer.allCases, id: \.self) { layer in
                    Button {
                        withAnimation { selection = layer }
                    } label: {
                        Label(layer.title, systemImage: layer.systemImage)
                            .font(.stoep(.subheadline, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .foregroundStyle(selection == layer ? Color.stoepOnAccent : .stoepInk)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(selection == layer ? .regular.tint(.stoepAccent).interactive() : .regular.interactive(), in: .capsule)
                    .accessibilityAddTraits(selection == layer ? .isSelected : [])
                }
            }
        }
    }
}

private struct NeighbourhoodCallout: View {
    let neighbourhood: OnboardingData.Neighbourhood

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: neighbourhood.name).font(.stoep(.headline)).foregroundStyle(.stoepInk)
                Spacer()
                Text(neighbourhood.score, format: .number.precision(.fractionLength(1)))
                    .font(.stoep(.value))
                    .foregroundStyle(.stoepAccentText)
            }
            Text(verbatim: neighbourhood.localizedSummary)
                .font(.stoep(.subheadline))
                .foregroundStyle(.stoepInkSecondary)
        }
        .padding(16)
        .frame(maxWidth: 320)
        .glassEffect(.regular, in: .rect(cornerRadius: StoepRadius.card))
        .accessibilityElement(children: .combine)
    }
}

private struct HintLabel: View {
    let text: LocalizedStringKey

    var body: some View {
        Label(text, systemImage: "hand.draw")
            .font(.stoep(.footnote, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.stoepAccent : Color.stoepInk.opacity(0.25))
                    .frame(width: index == current ? 20 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Page \(current + 1) of \(count)"))
    }
}
