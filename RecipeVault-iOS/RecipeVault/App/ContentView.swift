import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var preferencesStore: AppearancePreferencesStore

    var body: some View {
        Group {
            if let user = authManager.currentUser {
                AuthenticatedVaultShell(
                    userId: user.uid,
                    preferencesStore: preferencesStore
                )
                .id(user.uid)
            } else {
                AuthView()
            }
        }
    }
}

private enum VaultTab: Hashable {
    case cookbooks
    case family
    case export
}

private struct AuthenticatedVaultShell: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @EnvironmentObject private var timerManager: CookingTimerManager
    @Environment(\.vaultTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @StateObject private var viewModel: RecipeVaultViewModel
    @State private var selectedTab: VaultTab = .cookbooks
    @State private var showSettings = false
    @State private var showUpgrade = false
    @State private var showCaptureSheet = false
    @State private var editingRecipe: Recipe? = nil
    @State private var exportInitialCookbook: String? = nil

    init(userId: String, preferencesStore: AppearancePreferencesStore) {
        _viewModel = StateObject(wrappedValue: RecipeVaultViewModel(
            currentUserId: userId,
            preferencesStore: preferencesStore
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            if timerManager.isAlarmRinging {
                GlobalTimerAlarmBanner()
            }

            if sizeClass == .regular {
                NavigationSplitView {
                    List(selection: $selectedTab) {
                        Label("Cookbooks", systemImage: "book.closed.fill").tag(VaultTab.cookbooks)
                        Label("Family", systemImage: "person.2.fill").tag(VaultTab.family)
                        Label("Export", systemImage: "doc.richtext").tag(VaultTab.export)
                    }
                    .navigationTitle("Recipe Vault")
                } detail: {
                    tabContent(for: selectedTab)
                }
            } else {
                TabView(selection: $selectedTab) {
                    tabContent(for: .cookbooks)
                        .tabItem { Label("Cookbooks", systemImage: "book.closed.fill") }
                        .tag(VaultTab.cookbooks)
                        .badge(viewModel.batchImportState.isRunning ? viewModel.batchImportState.activeCount : 0)

                    tabContent(for: .family)
                        .tabItem { Label("Family", systemImage: "person.2.fill") }
                        .tag(VaultTab.family)

                    tabContent(for: .export)
                        .tabItem { Label("Export", systemImage: "doc.richtext") }
                        .tag(VaultTab.export)
                }
                .tint(theme.primary)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            SettingsSheet(viewModel: viewModel, onOpenUpgrade: {
                showSettings = false
                showUpgrade = true
            })
        }
        .sheet(isPresented: $showUpgrade) {
            UpgradeView()
        }
        .sheet(isPresented: $showCaptureSheet) {
            CaptureAndReviewView(viewModel: viewModel, existingRecipe: editingRecipe)
        }
        .sheet(isPresented: $viewModel.batchImportState.isSheetVisible) {
            BatchImportSheet(viewModel: viewModel)
        }
        .alert("Free AI Limit Reached", isPresented: $viewModel.showAiLimitPrompt) {
            Button("Upgrade to Family Plus") { showUpgrade = true }
            Button("Add Manual Recipe") {
                editingRecipe = nil
                showCaptureSheet = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You have used all 15 free AI uses. Upgrade to Family Plus for 1,000 monthly AI credits, or add recipes manually anytime.")
        }
    }

    @ViewBuilder
    private func tabContent(for tab: VaultTab) -> some View {
        switch tab {
        case .cookbooks:
            NavigationStack {
                CookbookView(
                    viewModel: viewModel,
                    onAddRecipe: {
                        editingRecipe = nil
                        showCaptureSheet = true
                    },
                    onOpenSettings: { showSettings = true },
                    onOpenUpgrade: { showUpgrade = true },
                    onOpenExport: { cookbook in
                        exportInitialCookbook = cookbook
                        selectedTab = .export
                    }
                )
            }
        case .family:
            NavigationStack {
                FamilyView(viewModel: viewModel, onOpenUpgrade: { showUpgrade = true })
            }
        case .export:
            NavigationStack {
                ExportHubView(viewModel: viewModel, initialCookbook: exportInitialCookbook)
            }
        }
    }
}

private struct GlobalTimerAlarmBanner: View {
    @EnvironmentObject private var timerManager: CookingTimerManager

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.and.waves.left.and.right.fill")
                .foregroundStyle(.red)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(timerManager.ringingTimerLabel ?? "Kitchen") Timer Done!")
                    .font(.subheadline.bold())
                Text("Kitchen alarm is ringing")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("+2 Min") { timerManager.snoozeAlarm(minutes: 2) }
                .buttonStyle(.bordered)
            Button("Stop") { timerManager.stopAlarm() }
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.red.opacity(0.14))
    }
}
