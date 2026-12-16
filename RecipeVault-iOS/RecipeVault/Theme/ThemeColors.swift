import SwiftUI
import UIKit

extension Color {
    // Warm editorial cookbook palette defaults (Light)
    static let parchmentLight = Color(hex: "#FBF7F0")
    static let linenLight = Color(hex: "#F3ECE0")
    static let cardCreamLight = Color(hex: "#FFFDF9")
    static let espressoInk = Color(hex: "#261E18")
    static let warmTaupe = Color(hex: "#6B5D52")
    static let softHairlineLight = Color(hex: "#E2D7C7")

    static let terracottaPrimary = Color(hex: "#B35029")
    static let sageAccent = Color(hex: "#4B6B53")
    static let honeyGold = Color(hex: "#C88A2B")
    static let berryRose = Color(hex: "#8C3B4A")
    static let slateBlue = Color(hex: "#3E5C76")

    // Dark editorial cookbook surfaces
    static let espressoDarkBg = Color(hex: "#1A1410")
    static let walnutDarkSurface = Color(hex: "#241C17")
    static let roastDarkCard = Color(hex: "#2E241E")
    static let creamInkDark = Color(hex: "#F4ECE1")
    static let mutedSandDark = Color(hex: "#BBAEA0")
    static let softHairlineDark = Color(hex: "#3F332B")

    init(hex: String) {
        let parsed = Color.parseHex(hex) ?? Color.terracottaFallback
        self = parsed
    }

    private static let terracottaFallback = Color(red: 0.702, green: 0.314, blue: 0.161)

    static func parseHex(_ hex: String) -> Color? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6 || cleaned.count == 8,
              let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        if cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            return Color(red: r, green: g, blue: b)
        } else {
            let a = Double((value >> 24) & 0xFF) / 255.0
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            return Color(red: r, green: g, blue: b, opacity: a)
        }
    }

    var luminanceValue: Double {
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
    }

    var contrastingOnColor: Color {
        luminanceValue > 0.45 ? .espressoInk : .white
    }

    func softContainer(isDark: Bool) -> Color {
        opacity(isDark ? 0.24 : 0.14)
    }
}

struct ColorSwatchOption: Identifiable, Hashable {
    let hex: String
    let name: String
    var id: String { hex }
}

enum CuratedSwatches {
    static let primary: [ColorSwatchOption] = [
        ColorSwatchOption(hex: "#B35029", name: "Terracotta"),
        ColorSwatchOption(hex: "#8C3B4A", name: "Spiced Plum"),
        ColorSwatchOption(hex: "#3E5C76", name: "Heirloom Indigo"),
        ColorSwatchOption(hex: "#7A542E", name: "Toasted Walnut"),
        ColorSwatchOption(hex: "#3D6B58", name: "Forest Sage")
    ]

    static let accent: [ColorSwatchOption] = [
        ColorSwatchOption(hex: "#4B6B53", name: "Rosemary Sage"),
        ColorSwatchOption(hex: "#C88A2B", name: "Golden Honey"),
        ColorSwatchOption(hex: "#9E4B3A", name: "Cinnamon Clay"),
        ColorSwatchOption(hex: "#5A6E82", name: "Pewter Blue"),
        ColorSwatchOption(hex: "#7C6354", name: "Warm Clove")
    ]
}
