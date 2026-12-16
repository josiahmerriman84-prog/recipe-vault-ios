import SwiftUI

struct ResolvedVaultTheme {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let accent: Color
    let onAccent: Color
    let accentContainer: Color
    let background: Color
    let surface: Color
    let cardSurface: Color
    let textPrimary: Color
    let textSecondary: Color
    let hairline: Color
    let isDark: Bool
    let typography: CookbookTypography

    static func resolve(
        appearance: AppearanceSettings,
        systemColorScheme: ColorScheme
    ) -> ResolvedVaultTheme {
        let isDark: Bool = {
            switch appearance.darkModePreference {
            case .system: return systemColorScheme == .dark
            case .light: return false
            case .dark: return true
            }
        }()

        let primary = Color.parseHex(appearance.primaryHex) ?? .terracottaPrimary
        let accent = Color.parseHex(appearance.accentHex) ?? .sageAccent

        return ResolvedVaultTheme(
            primary: primary,
            onPrimary: primary.contrastingOnColor,
            primaryContainer: primary.softContainer(isDark: isDark),
            accent: accent,
            onAccent: accent.contrastingOnColor,
            accentContainer: accent.softContainer(isDark: isDark),
            background: isDark ? .espressoDarkBg : .parchmentLight,
            surface: isDark ? .walnutDarkSurface : .linenLight,
            cardSurface: isDark ? .roastDarkCard : .cardCreamLight,
            textPrimary: isDark ? .creamInkDark : .espressoInk,
            textSecondary: isDark ? .mutedSandDark : .warmTaupe,
            hairline: isDark ? .softHairlineDark : .softHairlineLight,
            isDark: isDark,
            typography: CookbookTypography(
                pairing: appearance.fontPairing,
                useMonospaceMetadata: appearance.useMonospaceMetadata
            )
        )
    }
}

private struct VaultThemeKey: EnvironmentKey {
    static let defaultValue = ResolvedVaultTheme.resolve(
        appearance: AppearanceSettings(),
        systemColorScheme: .light
    )
}

extension EnvironmentValues {
    var vaultTheme: ResolvedVaultTheme {
        get { self[VaultThemeKey.self] }
        set { self[VaultThemeKey.self] = newValue }
    }
}
