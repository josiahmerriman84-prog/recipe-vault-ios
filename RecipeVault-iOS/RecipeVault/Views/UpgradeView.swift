import RevenueCat
import RevenueCatUI
import SwiftUI

struct UpgradeView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPlan: SubscriptionPlan = .yearly

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 40))
                            .foregroundStyle(theme.primary)
                        Text("Family Plus")
                            .font(theme.typography.display(28))
                            .foregroundStyle(theme.textPrimary)
                        Text("Unlock 1,000 monthly AI credits, Shared Family Cookbooks, and AI recipe adaptations.")
                            .font(theme.typography.body(15))
                            .foregroundStyle(theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 12)

                    if let offering = subscriptionManager.currentOffering,
                       subscriptionManager.isRevenueCatConfigured {
                        PaywallView(offering: offering)
                    } else {
                        fallbackPlansView
                    }

                    Button("Restore Purchases") {
                        Task { await subscriptionManager.restorePurchases() }
                    }
                    .font(theme.typography.body(14, weight: .semibold))
                    .foregroundStyle(theme.primary)

                    if let notice = subscriptionManager.billingNotice {
                        Text(notice)
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .padding(20)
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Upgrade")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private var fallbackPlansView: some View {
        VStack(spacing: 12) {
            ForEach(SubscriptionPlan.allCases) { plan in
                let isSelected = selectedPlan == plan
                Button {
                    selectedPlan = plan
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(plan.title).font(theme.typography.display(18))
                                if let badge = plan.badgeText {
                                    Text(badge)
                                        .font(theme.typography.metadata(10))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(theme.primary)
                                        .foregroundStyle(.white)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(plan.billingSubtext)
                                .font(theme.typography.body(12))
                                .foregroundStyle(theme.textSecondary)
                        }
                        Spacer()
                        Text(plan.priceLabel)
                            .font(theme.typography.metadata(15))
                            .bold()
                    }
                    .padding(16)
                    .background(theme.cardSurface)
                    .foregroundStyle(theme.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(isSelected ? theme.primary : theme.hairline, lineWidth: isSelected ? 2 : 1)
                    )
                }
            }

            Text("Configure REVENUECAT_API_KEY in Secrets.xcconfig to enable live App Store purchases.")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
        }
    }
}
