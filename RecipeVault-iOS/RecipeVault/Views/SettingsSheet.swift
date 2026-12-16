import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    let onOpenUpgrade: () -> Void

    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var preferencesStore: AppearancePreferencesStore
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Family Plus & AI Credits") {
                    HStack {
                        Text("Plan")
                        Spacer()
                        Text(subscriptionManager.isProActive ? "Family Plus Pro" : "Free")
                            .foregroundStyle(theme.primary)
                            .fontWeight(.semibold)
                    }
                    HStack {
                        Text("AI Credits Remaining")
                        Spacer()
                        Text("\(subscriptionManager.totalAiCreditsRemaining)")
                            .font(theme.typography.metadata(13))
                    }
                    Button("Manage Plan & Credits") { onOpenUpgrade() }
                }

                Section("Appearance") {
                    Picker("Dark Mode", selection: $preferencesStore.appearance.darkModePreference) {
                        ForEach(DarkModePreference.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    Picker("Font Pairing", selection: $preferencesStore.appearance.fontPairing) {
                        ForEach(FontPairing.allCases) { pairing in
                            Text(pairing.label).tag(pairing)
                        }
                    }
                    Toggle("Monospace Metadata", isOn: $preferencesStore.appearance.useMonospaceMetadata)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Primary Color")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            ForEach(CuratedSwatches.primary) { swatch in
                                Circle()
                                    .fill(Color(hex: swatch.hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle().stroke(Color.primary, lineWidth: preferencesStore.appearance.primaryHex == swatch.hex ? 2.5 : 0)
                                    )
                                    .onTapGesture {
                                        preferencesStore.appearance.primaryHex = swatch.hex
                                    }
                            }
                        }
                    }
                }

                Section("AI & Cooking") {
                    Picker("AI Model", selection: $preferencesStore.appearance.aiModelPreference) {
                        ForEach(AiModelPreference.allCases) { model in
                            Text(model.displayName).tag(model)
                        }
                    }
                    Toggle("Show Step Ingredients in Cook Mode", isOn: $preferencesStore.appearance.cookIngredientsWithSteps)
                }

                Section("Account") {
                    if let email = authManager.currentUser?.email {
                        Text(email).foregroundStyle(.secondary)
                    }
                    Button("Sign Out") {
                        authManager.signOut()
                        dismiss()
                    }
                    Button("Delete Account", role: .destructive) {
                        showDeleteConfirm = true
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Delete Account?", isPresented: $showDeleteConfirm) {
                Button("Delete Permanently", role: .destructive) {
                    Task {
                        try? await authManager.deleteAccount()
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes your account and cannot be undone.")
            }
        }
    }
}
