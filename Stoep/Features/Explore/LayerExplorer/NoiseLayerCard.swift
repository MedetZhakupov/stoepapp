import SwiftUI

/// Backed by a live RIVM raster overlay (`MapLayerCatalog.noiseTiles`); the day/night picker here
/// swaps which RIVM tileset `MapboxMapView` renders via `map.noiseTimeOfDay`.
struct NoiseLayerCard: View {
    let report: Report?
    @Bindable var map: MapState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Noise over a whole day", systemImage: "speaker.wave.3")
                .font(.stoep(.headline))

            noiseScaleBar

            Picker("Time of day", selection: $map.noiseTimeOfDay) {
                ForEach(NoiseTimeOfDay.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)

            if let db = report?.risks?.noiseDb {
                HStack(alignment: .firstTextBaseline) {
                    Text("At this address")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text("\(db) dB")
                        .font(.stoep(.value))
                    RiskCapsule(level: db < 55 ? .low : db < 65 ? .medium : .high)
                }
            }

            Text("RIVM road traffic noise, Atlas Leefomgeving.")
                .font(.stoep(.source))
                .foregroundStyle(.secondary)
        }
    }

    private var noiseScaleBar: some View {
        HStack(spacing: 8) {
            Text("45").font(.stoep(.source)).foregroundStyle(.secondary)
            LinearGradient(colors: [.yellow, .orange, .red, .purple, .blue], startPoint: .leading, endPoint: .trailing)
                .frame(height: 8)
                .clipShape(.capsule)
            Text("80+ dB").font(.stoep(.source)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Noise scale from 45 to over 80 decibels"))
    }
}
