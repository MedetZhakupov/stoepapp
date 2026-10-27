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

extension StoepDesignTests {
    static let textTokens = ["Ink", "InkSecondary", "AccentText", "RiskLowText", "RiskMediumText", "RiskHighText"]
    static let groundTokens = ["Background", "Surface", "Tile", "GroupedBackground"]

    /// WCAG AA (4.5:1) for every text token on every ground, in light and dark (SPEC v2 §4.1).
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func textTokensPassAA(style: UIUserInterfaceStyle) {
        let traits = UITraitCollection(userInterfaceStyle: style)
        for text in Self.textTokens {
            for ground in Self.groundTokens {
                let ratio = UIColor(named: text)!.resolvedColor(with: traits)
                    .contrast(with: UIColor(named: ground)!.resolvedColor(with: traits))
                #expect(ratio >= 4.5, "\(text) on \(ground) (\(style == .dark ? "dark" : "light")): \(ratio)")
            }
        }
        for (text, fill) in [("OnAccent", "AccentColor"), ("OnBrick", "Brick")] {
            let ratio = UIColor(named: text)!.resolvedColor(with: traits).contrast(with: UIColor(named: fill)!.resolvedColor(with: traits))
            #expect(ratio >= 4.5, "\(text) on \(fill): \(ratio)")
        }
    }

    @Test func darkGroundIsNightBlue() {
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        #expect(UIColor(named: "Background")!.resolvedColor(with: dark).hex == "0B1022")
    }
}

private extension UIColor {
    func contrast(with other: UIColor) -> Double {
        let (l1, l2) = (luminance, other.luminance)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    var luminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
