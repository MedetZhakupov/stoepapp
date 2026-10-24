import SwiftUI

struct ReportSectionView<Content: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    var source: Report.SourceRef?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.stoep(.section))
                .accessibilityAddTraits(.isHeader)
            content
            if let source {
                SourceFootnote(source: source)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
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
                value.font(.stoep(.value)).multilineTextAlignment(.trailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                labelView
                value.font(.stoep(.value))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var labelView: some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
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
                .foregroundStyle(.secondary)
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
        .foregroundStyle(.secondary)
    }
}

/// Risk level as a coloured capsule with a text label (never colour alone).
struct RiskCapsule: View {
    let level: RiskLevel

    var body: some View {
        Text(level.title)
            .font(.stoep(.subheadline, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .foregroundStyle(level.color)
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

    var color: Color {
        switch self {
        case .low: .green
        case .medium: .orange
        case .high: .red
        case .unknown: .gray
        }
    }
}

struct EnergyLabelBadge: View {
    let label: String

    var body: some View {
        Text(verbatim: label)
            .font(.stoep(.energyLetter))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color, in: .rect(cornerRadius: 6))
            .accessibilityLabel(Text("Energy label \(label)"))
    }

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
