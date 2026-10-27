import SwiftUI

/// Manrope type styles. Each one scales with Dynamic Type relative to a system text style.
enum StoepTextStyle: CaseIterable {
    /// Screen titles (Find, Saved, About), onboarding, paywall.
    case display
    /// Address in the report, sheet titles.
    case title
    /// Report section headers, layer-card headlines.
    case section
    /// Row titles, button labels.
    case headline
    /// Default copy.
    case body
    /// Fact values, prices, dB, metres, years.
    case value
    /// Explanations, popovers, notes.
    case callout
    /// Lines under titles.
    case subheadline
    /// Disclaimers, terms, hints.
    case footnote
    /// Tile labels, legends, tab labels.
    case caption
    /// "Source: name, date" footnotes.
    case source
    /// The energy badge letter.
    case energyLetter

    var size: CGFloat {
        switch self {
        case .display: 34
        case .title: 22
        case .section: 20
        case .headline, .body, .value, .energyLetter: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .source: 11
        }
    }

    var weight: Font.Weight {
        switch self {
        case .display, .title, .energyLetter: .heavy
        case .section, .headline, .value: .bold
        case .caption: .semibold
        case .body, .callout, .subheadline, .footnote, .source: .medium
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .display: .largeTitle
        case .title: .title2
        case .section: .title3
        case .headline, .energyLetter: .headline
        case .body, .value: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .source: .caption2
        }
    }

    /// Letter spacing in points. Only the large styles are tightened.
    var tracking: CGFloat {
        switch self {
        case .display: -0.6
        case .title: -0.3
        default: 0
        }
    }

    /// Running copy keeps proportional figures; everything else lines numbers up.
    var usesTabularFigures: Bool {
        switch self {
        case .body, .callout: false
        default: true
        }
    }
}

extension Font {
    static func stoep(_ style: StoepTextStyle) -> Font {
        stoep(style, weight: style.weight)
    }

    /// A Stoep style at another weight, e.g. risk words in `subheadline` at bold.
    static func stoep(_ style: StoepTextStyle, weight: Font.Weight) -> Font {
        let font = Font.custom(Manrope.postScriptName(for: weight), size: style.size, relativeTo: style.relativeTo)
        return style.usesTabularFigures ? font.monospacedDigit() : font
    }
}

extension View {
    /// An SF Symbol size that scales with Dynamic Type, for icons that sit inline with text.
    /// Icons inside fixed-size controls (44 pt buttons, icon wells) keep a fixed `.system(size:)`.
    func scaledSymbol(size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> some View {
        modifier(ScaledSymbol(size: size, weight: weight, style: style))
    }

    /// Font plus the style's tracking. Use for `display` and `title`, which are tightened.
    func stoepFont(_ style: StoepTextStyle) -> some View {
        font(.stoep(style)).tracking(style.tracking)
    }
}

/// Manrope ships as one variable font (`Resources/Fonts`); its named instances are addressed by PostScript name.
enum Manrope {
    static func postScriptName(for weight: Font.Weight) -> String {
        switch weight {
        case .heavy, .black: "Manrope-ExtraBold"
        case .bold: "Manrope-Bold"
        case .semibold: "Manrope-SemiBold"
        case .regular, .light, .thin, .ultraLight: "Manrope-Regular"
        default: "Manrope-Medium"
        }
    }
}

private struct ScaledSymbol: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight, style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}
