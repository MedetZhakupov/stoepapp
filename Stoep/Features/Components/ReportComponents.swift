import CoreLocation
import SwiftUI

struct ReportSectionView<Content: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    var source: Report.SourceRef?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(.stoepAccentText)
            }
            .font(.stoep(.section))
            .foregroundStyle(.stoepInk)
            .accessibilityAddTraits(.isHeader)
            content
            if let source {
                SourceFootnote(source: source)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.card))
    }
}

/// A labelled number with a plain-language explanation behind an info button.
struct FactRow<Value: View>: View {
    let label: LocalizedStringKey
    var info: LocalizedStringKey?
    @ViewBuilder var value: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                labelView
                Spacer(minLength: 12)
                value.font(.stoep(.value)).foregroundStyle(.stoepInk).multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                labelView
                value.font(.stoep(.value)).foregroundStyle(.stoepInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var labelView: some View {
        HStack(spacing: 4) {
            Text(label).font(.stoep(.body)).foregroundStyle(.stoepInkSecondary)
            if let info {
                InfoButton(text: info)
            }
        }
    }
}

struct InfoButton: View {
    let text: LocalizedStringKey
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "info.circle")
                .imageScale(.small)
                .foregroundStyle(.stoepInkSecondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text("More info"))
        .popover(isPresented: $isPresented) {
            Text(text)
                .font(.stoep(.callout))
                .padding()
                .frame(idealWidth: 280)
                .fixedSize(horizontal: false, vertical: true)
                .presentationCompactAdaptation(.popover)
        }
    }
}

struct SourceFootnote: View {
    let source: Report.SourceRef

    var body: some View {
        Group {
            if let asOf = source.asOf {
                Text("Source: \(source.name), \(asOf.formatted(date: .abbreviated, time: .omitted))")
            } else {
                Text("Source: \(source.name)")
            }
        }
        .font(.stoep(.source))
        .foregroundStyle(.stoepInkSecondary)
    }
}

/// Risk level as a coloured capsule with a text label (never colour alone).
struct RiskCapsule: View {
    let level: RiskLevel

    var body: some View {
        Text(level.title)
            .font(.stoep(.subheadline, weight: .bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .foregroundStyle(level.textColor)
            .background(level.color.opacity(0.15), in: .capsule)
    }
}

extension RiskLevel {
    var title: LocalizedStringKey {
        switch self {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .unknown: "Unknown"
        }
    }

    /// System status colour, used for tints and map overlays.
    var color: Color {
        switch self {
        case .low: .green
        case .medium: .orange
        case .high: .red
        case .unknown: .gray
        }
    }

    /// Text colour for the risk word on a 15% tint of `color` (WCAG AA in both modes).
    var textColor: Color {
        switch self {
        case .low: .stoepRiskLowText
        case .medium: .stoepRiskMediumText
        case .high: .stoepRiskHighText
        case .unknown: .stoepInkSecondary
        }
    }

    /// Flood depth in metres: low under 0.2 m, high from 0.5 m.
    init(floodDepthM depth: Double) {
        self = depth < 0.2 ? .low : depth < 0.5 ? .medium : .high
    }

    /// Lden noise in dB: low under 55, high from 65.
    init(noiseDb db: Int) {
        self = db < 55 ? .low : db < 65 ? .medium : .high
    }
}

struct EnergyLabelBadge: View {
    let label: String

    var body: some View {
        Text(verbatim: label)
            .font(.stoep(.energyLetter))
            // Dark in both modes so every label colour stays readable.
            .foregroundStyle(Self.letterColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color, in: .rect(cornerRadius: StoepRadius.badge))
            .accessibilityLabel(Text("Energy label \(label)"))
    }

    private static let letterColor = Color(red: 0x0F / 255, green: 0x1A / 255, blue: 0x3A / 255)

    private var color: Color {
        switch label.prefix(1) {
        case "A": .green
        case "B": Color(red: 0.45, green: 0.72, blue: 0.2)
        case "C": Color(red: 0.75, green: 0.75, blue: 0.1)
        case "D": .yellow.mix(with: .orange, by: 0.4)
        case "E": .orange
        case "F": .orange.mix(with: .red, by: 0.5)
        default: .red
        }
    }
}

/// Compass names for sun directions, e.g. the sunny side of a building.
enum CompassDirection {
    static func name(for azimuth: Double) -> String {
        let names = [
            String(localized: "north"), String(localized: "north-east"), String(localized: "east"), String(localized: "south-east"),
            String(localized: "south"), String(localized: "south-west"), String(localized: "west"), String(localized: "north-west"),
        ]
        let index = Int((azimuth / 45).rounded()) % 8
        return names[index]
    }

    /// Direction the sun is in at noon on `date` — a simple stand-in for real shadow analysis,
    /// which would need the building's footprint and orientation.
    static func sunnySide(at coordinate: CLLocationCoordinate2D, on date: Date = .now) -> String {
        let noon = Calendar.current.startOfDay(for: date).addingTimeInterval(12 * 3600)
        return name(for: SolarCalculator.position(at: noon, coordinate: coordinate).azimuthDegrees)
    }
}

extension Double {
    /// Water depth in metres with one decimal: "0.3 m".
    var formattedDepth: String {
        Measurement(value: self, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }
}

extension Int {
    /// Distances as "650 m" or "1.5 km" in the current locale.
    var formattedDistance: String {
        if self < 1000 {
            return Measurement(value: Double(self), unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .asProvided))
        }
        return Measurement(value: Double(self) / 1000, unit: UnitLength.kilometers)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }

    var formattedArea: String {
        Measurement(value: Double(self), unit: UnitArea.squareMeters).formatted(.measurement(width: .abbreviated, usage: .asProvided))
    }
}
