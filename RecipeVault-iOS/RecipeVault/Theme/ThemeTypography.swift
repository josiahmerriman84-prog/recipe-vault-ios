import SwiftUI

enum FontPairing: String, CaseIterable, Codable, Identifiable {
    case heirloomEditorial = "heirloom"
    case sundayBistro = "bistro"
    case modernStudio = "modern"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .heirloomEditorial: return "Heirloom Editorial"
        case .sundayBistro: return "Sunday Bistro"
        case .modernStudio: return "Modern Kitchen"
        }
    }

    var description: String {
        switch self {
        case .heirloomEditorial: return "Playfair Display serif headings with crisp Plus Jakarta Sans body"
        case .sundayBistro: return "Playfair Display headings paired with warm Lora book serif"
        case .modernStudio: return "Clean Outfit display headings with Plus Jakarta Sans body"
        }
    }

    var displayFontName: String {
        switch self {
        case .heirloomEditorial, .sundayBistro: return "PlayfairDisplay-Bold"
        case .modernStudio: return "Outfit-Bold"
        }
    }

    var bodyFontName: String {
        switch self {
        case .heirloomEditorial, .modernStudio: return "PlusJakartaSans-Regular"
        case .sundayBistro: return "Lora-Regular"
        }
    }

    static func fromId(_ id: String?) -> FontPairing {
        guard let id else { return .heirloomEditorial }
        return FontPairing(rawValue: id) ?? .heirloomEditorial
    }
}

struct CookbookTypography {
    let pairing: FontPairing
    let useMonospaceMetadata: Bool

    func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.custom(pairing.displayFontName, size: size).weight(weight)
    }

    func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.custom(pairing.bodyFontName, size: size).weight(weight)
    }

    func metadata(_ size: CGFloat = 12) -> Font {
        if useMonospaceMetadata {
            return Font.custom("JetBrainsMono-Regular", size: size)
        } else {
            return body(size, weight: .medium)
        }
    }
}
