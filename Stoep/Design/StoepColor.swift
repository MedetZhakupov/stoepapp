import SwiftUI

/// The Delft palette. Every colour has a light and a dark value in the asset catalog;
/// views use these tokens and never a hex literal. Shared with the share extension.
extension ShapeStyle where Self == Color {
    /// Delft blue: primary buttons (Save included), links, the selected layer, the home pin, chart lines. Also the app tint.
    static var stoepAccent: Color { Color("AccentColor") }
    /// The accent used as text: value ranges, links, section icons.
    static var stoepAccentText: Color { Color("AccentText") }
    /// Text and icons on accent fills.
    static var stoepOnAccent: Color { Color("OnAccent") }
    /// Icon wells, the paste-link row, the selected tab pill.
    static var stoepAccentTint: Color { Color("AccentTint") }
    /// The small brick accent (SPEC v2 §4.1): the selected building, upcoming-works markers and Stoep Pass
    /// marks (pass badge, lock glyph). Never for body text, status or large areas.
    static var stoepBrick: Color { Color("Brick") }
    static var stoepOnBrick: Color { Color("OnBrick") }
    /// The sun disc in the sun study. Decorative only, never text.
    static var stoepSun: Color { Color("Sun") }

    /// Primary text. Never pure black.
    static var stoepInk: Color { Color("Ink") }
    /// Fact labels, captions, source footnotes.
    static var stoepInkSecondary: Color { Color("InkSecondary") }
    /// Chevrons and clear buttons only, never text.
    static var stoepInkTertiary: Color { Color("InkTertiary") }
    /// Hairlines between list rows.
    static var stoepSeparator: Color { Color("Separator") }

    /// Page ground.
    static var stoepBackground: Color { Color("Background") }
    /// Sheets, cards over the map, the layer-focus card, list cards.
    static var stoepSurface: Color { Color("Surface") }
    /// Fact tiles, report sections, chips, segmented controls.
    static var stoepTile: Color { Color("Tile") }
    /// Behind the Saved and About lists.
    static var stoepGroupedBackground: Color { Color("GroupedBackground") }

    static var stoepRiskLowText: Color { Color("RiskLowText") }
    static var stoepRiskMediumText: Color { Color("RiskMediumText") }
    static var stoepRiskHighText: Color { Color("RiskHighText") }
}

/// Corner radii. Buttons, chips and capsules use `.capsule`.
enum StoepRadius {
    static let badge: CGFloat = 6
    static let tile: CGFloat = 18
    static let card: CGFloat = 20
    static let control: CGFloat = 22
    static let list: CGFloat = 26
    static let focusCard: CGFloat = 28
    static let panel: CGFloat = 32
    static let sheet: CGFloat = 36
}

extension View {
    /// The shadow for things that float over the map (sheet, focus card).
    func stoepFloatingShadow(y: CGFloat = -2) -> some View {
        shadow(color: .stoepInk.opacity(0.14), radius: 24, y: y)
    }
}
