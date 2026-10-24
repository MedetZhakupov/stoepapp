import SwiftUI
import Testing
import UIKit
@testable import Stoep

struct StoepDesignTests {
    @Test(arguments: [Font.Weight.medium, .semibold, .bold, .heavy])
    func manropeWeightIsBundled(weight: Font.Weight) {
        #expect(UIFont(name: Manrope.postScriptName(for: weight), size: 17) != nil)
    }

    @Test(arguments: ["AccentColor", "AccentText", "OnAccent", "AccentTint", "Brick", "OnBrick", "Sun", "Ink", "InkSecondary",
                      "InkTertiary", "Separator", "Background", "Surface", "Tile", "GroupedBackground",
                      "RiskLowText", "RiskMediumText", "RiskHighText"])
    func colourSetExists(name: String) {
        #expect(UIColor(named: name) != nil)
    }

    @Test func accentIsDelftBlueInLightAndDark() {
        let accent = UIColor(named: "AccentColor")!
        let light = accent.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = accent.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        #expect(light.hex == "2340A0")
        #expect(dark.hex == "7B97F0")
    }
}

private extension UIColor {
    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
