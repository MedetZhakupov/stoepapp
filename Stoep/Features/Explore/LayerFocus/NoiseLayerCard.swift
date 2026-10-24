import SwiftUI

/// Backed by a live RIVM raster overlay (`MapLayerCatalog.noiseTiles`); the day/night picker here
/// swaps which RIVM tileset `MapboxMapView` renders via `map.noiseTimeOfDay`.
struct NoiseLayerCard: View {
    let report: Report?
    @Bindable var map: MapState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Noise over a whole day")
                .font(.stoep(.section))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)

            NoiseScale(marker: report?.risks?.noiseDb)

            Picker("Time of day", selection: $map.noiseTimeOfDay) {
                ForEach(NoiseTimeOfDay.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)

            if let db = report?.risks?.noiseDb {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("At this address")
                        .font(.stoep(.body))
                        .foregroundStyle(.stoepInkSecondary)
                    Spacer(minLength: 8)
                    Text("\(db) dB")
                        .font(.stoep(.value))
                        .foregroundStyle(.stoepInk)
                    RiskCapsule(level: RiskLevel(noiseDb: db))
                }
                .accessibilityElement(children: .combine)
            }

            Text("RIVM road traffic noise, Atlas Leefomgeving.")
                .font(.stoep(.source))
                .foregroundStyle(.stoepInkSecondary)
        }
    }
}

/// Seven equal steps from 45 to 80+ dB in the RIVM legend colours, with a marker at the address's value.
struct NoiseScale: View {
    var marker: Int?

    static let steps: [Color] = [
        .yellow,
        Color(red: 1, green: 0.75, blue: 0),      // amber
        .orange,
        Color(red: 0.89, green: 0.3, blue: 0.16), // vermilion
        .red,
        .purple,
        .blue,
    ]

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { _, color in
                        Rectangle().fill(color)
                    }
                }
                .frame(height: 10)
                .clipShape(.capsule)
                .overlay(alignment: .leading) {
                    if let marker {
                        let fraction = min(max(Double(marker - 45) / 35, 0), 1)
                        Capsule()
                            .fill(.stoepInk)
                            .frame(width: 4, height: 20)
                            .overlay(Capsule().stroke(.stoepSurface, lineWidth: 1.5))
                            .offset(x: fraction * (geometry.size.width - 4))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 20)
            HStack {
                Text(verbatim: "45")
                Spacer()
                Text("80+ dB")
            }
            .font(.stoep(.caption))
            .foregroundStyle(.stoepInkSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Noise scale from 45 to over 80 decibels"))
    }
}
