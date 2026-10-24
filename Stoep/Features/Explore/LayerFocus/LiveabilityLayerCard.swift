import SwiftUI

/// Leefbaarometer score for the neighbourhood, against the city average.
struct LiveabilityLayerCard: View {
    let report: Report?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Liveability")
                    .font(.stoep(.section))
                    .foregroundStyle(.stoepInk)
                    .accessibilityAddTraits(.isHeader)
                if let name = report?.neighbourhood?.name {
                    Text(verbatim: name)
                        .font(.stoep(.subheadline))
                        .foregroundStyle(.stoepInkSecondary)
                }
            }

            if let liveability = report?.neighbourhood?.liveability {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(liveability.score, format: .number.precision(.fractionLength(1)))
                        .stoepFont(.display)
                        .foregroundStyle(.stoepInk)
                    Text("out of 5 · city average \(liveability.cityAvg.formatted(.number.precision(.fractionLength(1))))")
                        .font(.stoep(.subheadline))
                        .foregroundStyle(.stoepInkSecondary)
                }
                .accessibilityElement(children: .combine)

                LiveabilityBar(score: liveability.score, cityAverage: liveability.cityAvg)
            } else {
                Text("No liveability score for this neighbourhood yet.")
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
            }

            Text("Leefbaarometer score from 1 to 5, based on housing, safety, services and environment.")
                .font(.stoep(.callout))
                .foregroundStyle(.stoepInk)
                .fixedSize(horizontal: false, vertical: true)

            if let source = report?.source(for: .neighbourhood) {
                SourceFootnote(source: source)
            }
        }
    }
}

/// A 1–5 bar filled to the score, with a tick at the city average.
struct LiveabilityBar: View {
    let score: Double
    let cityAverage: Double

    private func fraction(_ value: Double) -> Double { min(max((value - 1) / 4, 0), 1) }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.stoepTile)
                    Capsule().fill(.stoepAccent).frame(width: max(width * fraction(score), 10))
                }
                .frame(height: 10)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(.stoepInk)
                        .frame(width: 3, height: 20)
                        .offset(x: fraction(cityAverage) * (width - 3))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 20)
            HStack {
                ForEach(1...5, id: \.self) { value in
                    Text(value, format: .number)
                    if value < 5 { Spacer() }
                }
            }
            .font(.stoep(.caption))
            .foregroundStyle(.stoepInkSecondary)
        }
        .accessibilityHidden(true)
    }
}
