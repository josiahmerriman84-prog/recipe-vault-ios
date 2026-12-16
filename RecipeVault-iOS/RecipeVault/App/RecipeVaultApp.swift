import FirebaseCore
import GoogleSignIn
import SwiftUI

@main
struct RecipeVaultApp: App {
    @StateObject private var authManager: AuthManager
    @StateObject private var preferencesStore = AppearancePreferencesStore()
    @StateObject private var subscriptionManager = SubscriptionManager.shared
    @StateObject private var timerManager = CookingTimerManager.shared
    @Environment(\.colorScheme) private var systemColorScheme

    init() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        SubscriptionManager.shared.configureIfNeeded()
        _authManager = StateObject(wrappedValue: AuthManager())
    }

    var body: some Scene {
        WindowGroup {
            let resolvedTheme = ResolvedVaultTheme.resolve(
                appearance: preferencesStore.appearance,
                systemColorScheme: systemColorScheme
            )

            ContentView()
                .environmentObject(authManager)
                .environmentObject(preferencesStore)
                .environmentObject(subscriptionManager)
                .environmentObject(timerManager)
                .environment(\.vaultTheme, resolvedTheme)
                .preferredColorScheme(preferredScheme(for: preferencesStore.appearance.darkModePreference))
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
                .onAppear {
                    timerManager.requestNotificationPermission()
                }
        }
    }

    private func preferredScheme(for pref: DarkModePreference) -> ColorScheme? {
        switch pref {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
