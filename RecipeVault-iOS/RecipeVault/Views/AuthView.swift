import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.vaultTheme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    Spacer(minLength: 36)

                    if let uiImage = UIImage(named: "img_cookbook_hero") {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .stroke(theme.hairline, lineWidth: 1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(theme.primaryContainer)
                            .frame(height: 180)
                            .overlay {
                                Image(systemName: "book.pages.fill")
                                    .font(.system(size: 54))
                                    .foregroundStyle(theme.primary)
                            }
                    }

                    VStack(spacing: 10) {
                        Text("Family Recipe Vault")
                            .font(theme.typography.display(32))
                            .foregroundStyle(theme.textPrimary)
                            .multilineTextAlignment(.center)

                        Text("Heirloom cards, digitized with care and ready for your family cookbook.")
                            .font(theme.typography.body(16))
                            .foregroundStyle(theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }

                    VStack(spacing: 14) {
                        SignInWithAppleButton(.signIn) { request in
                            authManager.prepareAppleSignInRequest(request)
                        } onCompletion: { result in
                            Task { await authManager.handleAppleSignInCompletion(result) }
                        }
                        .signInWithAppleButtonStyle(theme.isDark ? .white : .black)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        Button {
                            Task { await authManager.signInWithGoogle() }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "g.circle.fill")
                                    .font(.title3)
                                Text("Sign in with Google")
                                    .font(theme.typography.body(16, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(theme.cardSurface)
                            .foregroundStyle(theme.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(theme.hairline, lineWidth: 1.5)
                            )
                        }
                        .disabled(authManager.isBusy)
                    }
                    .padding(.top, 8)

                    if authManager.isBusy {
                        ProgressView("Signing in...")
                            .tint(theme.primary)
                    }

                    if let error = authManager.errorMessage {
                        Text(error)
                            .font(theme.typography.body(13))
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Spacer(minLength: 24)
                }
                .padding(24)
            }
        }
    }
}
