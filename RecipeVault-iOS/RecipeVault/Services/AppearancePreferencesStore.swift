import Combine
import Foundation

@MainActor
final class AppearancePreferencesStore: ObservableObject {
    @Published var appearance: AppearanceSettings {
        didSet { save(appearance) }
    }

    private let defaults: UserDefaults
    private let key = "recipe_vault_appearance_settings_v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(AppearanceSettings.self, from: data) {
            self.appearance = decoded
        } else {
            self.appearance = AppearanceSettings()
        }
    }

    private func save(_ settings: AppearanceSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
