import SwiftUI

struct FamilyView: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    let onOpenUpgrade: () -> Void

    @Environment(\.vaultTheme) private var theme
    @State private var showCreateSheet = false
    @State private var newName = ""
    @State private var newDesc = ""
    @State private var inviteCodeInput = ""
    @State private var statusMessage: String? = nil
    @State private var isBusy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                joinSection
                sharedCookbooksSection
                if let statusMessage {
                    Text(statusMessage)
                        .font(theme.typography.body(13))
                        .foregroundStyle(theme.primary)
                }
            }
            .padding(16)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Family Cookbooks")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if viewModel.subscriptionManager.isProActive {
                        showCreateSheet = true
                    } else {
                        onOpenUpgrade()
                    }
                } label: {
                    Label("Create Shared", systemImage: "plus.circle.fill")
                        .foregroundStyle(theme.primary)
                }
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            NavigationStack {
                Form {
                    TextField("Cookbook Name (e.g. Grandma's Kitchen)", text: $newName)
                    TextField("Description (optional)", text: $newDesc)
                }
                .navigationTitle("New Shared Cookbook")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Cancel") { showCreateSheet = false } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Create") {
                            Task {
                                isBusy = true
                                defer { isBusy = false }
                                do {
                                    _ = try await viewModel.createSharedCookbook(name: newName, description: newDesc)
                                    newName = ""
                                    newDesc = ""
                                    showCreateSheet = false
                                } catch {
                                    statusMessage = error.localizedDescription
                                }
                            }
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || isBusy)
                    }
                }
            }
        }
    }

    private var joinSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Join a Family Cookbook")
                .font(theme.typography.display(20))
                .foregroundStyle(theme.textPrimary)
            HStack(spacing: 10) {
                TextField("6-character invite code", text: $inviteCodeInput)
                    .textInputAutocapitalization(.characters)
                    .padding(12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Button("Join") {
                    Task { await joinByCode() }
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.primary)
                .disabled(inviteCodeInput.trimmingCharacters(in: .whitespaces).isEmpty || isBusy)
            }
        }
        .padding(16)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.hairline, lineWidth: 1))
    }

    private var sharedCookbooksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your Shared Cookbooks")
                .font(theme.typography.display(20))
                .foregroundStyle(theme.textPrimary)

            if viewModel.sharedCookbooks.isEmpty {
                Text("No shared family cookbooks yet. Join with an invite code above or create one with Family Plus.")
                    .font(theme.typography.body(14))
                    .foregroundStyle(theme.textSecondary)
            } else {
                ForEach(viewModel.sharedCookbooks) { cb in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(cb.name)
                                .font(theme.typography.display(18))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text("\(cb.effectiveMemberCount) members")
                                .font(theme.typography.metadata(11))
                                .foregroundStyle(theme.textSecondary)
                        }
                        if !cb.inviteCode.isEmpty {
                            HStack {
                                Text("Invite Code: \(cb.inviteCode)")
                                    .font(theme.typography.metadata(12))
                                    .foregroundStyle(theme.primary)
                                Spacer()
                                Button("Copy") {
                                    UIPasteboard.general.string = cb.inviteCode
                                    statusMessage = "Copied invite code \(cb.inviteCode)"
                                }
                                .font(.caption)
                            }
                        }
                        if cb.isReadOnlyDueToHostDowngrade(currentUserId: viewModel.currentUserId, isCurrentUserPremium: viewModel.subscriptionManager.isProActive) {
                            Text(SubscriptionPolicy.sharedDowngradeReadOnlyBanner)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(14)
                    .background(theme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.hairline, lineWidth: 1))
                }
            }
        }
    }

    private func joinByCode() async {
        isBusy = true
        defer { isBusy = false }
        do {
            guard let invite = try await viewModel.repository.lookupInvite(code: inviteCodeInput) else {
                statusMessage = "No active invite found for that code."
                return
            }
            try await viewModel.repository.joinSharedCookbook(invite: invite, userId: viewModel.currentUserId, displayName: "Family Member")
            inviteCodeInput = ""
            statusMessage = "Joined \"\(invite.cookbookName)\"!"
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
