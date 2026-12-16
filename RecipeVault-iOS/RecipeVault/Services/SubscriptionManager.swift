import FirebaseAuth
import Foundation
import RevenueCat

enum SubscriptionPlan: String, CaseIterable, Identifiable {
    case yearly = "family_plus_yearly"
    case monthly = "family_plus_monthly"

    var id: String { rawValue }

    var productId: String {
        switch self {
        case .yearly: return SubscriptionManager.productIdYearly
        case .monthly: return SubscriptionManager.productIdMonthly
        }
    }

    var title: String {
        switch self {
        case .yearly: return "Yearly"
        case .monthly: return "Monthly"
        }
    }

    var priceLabel: String {
        switch self {
        case .yearly: return "$39.99/yr"
        case .monthly: return "$4.99/mo"
        }
    }

    var billingSubtext: String {
        switch self {
        case .yearly: return "7-day free trial • Save 33% ($3.33/mo)"
        case .monthly: return "Billed monthly • Cancel anytime"
        }
    }

    var badgeText: String? {
        self == .yearly ? "BEST VALUE" : nil
    }
}

struct SubscriptionStatusSummary: Equatable {
    var isProActive: Bool = false
    var activeProductId: String? = nil
    var expirationFormatted: String? = nil
    var willRenew: Bool = false
    var managementURL: URL? = nil
    var originalAppUserId: String? = nil
    var isPromotional: Bool = false
    var isLifetime: Bool = false
}

@MainActor
final class SubscriptionManager: ObservableObject {
    static let shared = SubscriptionManager()

    static let entitlementId = "recipe_vault_pro"
    static let productIdYearly = "family_plus_yearly"
    static let productIdMonthly = "family_plus_monthly"
    static let freeAiScanLimit = 15
    static let proMonthlyCreditsLimit = 1000

    @Published var isProActive: Bool = false
    @Published var isRevenueCatConfigured: Bool = false
    @Published var isBillingBusy: Bool = false
    @Published var currentOffering: Offering? = nil
    @Published var statusSummary: SubscriptionStatusSummary = SubscriptionStatusSummary()
    @Published var billingNotice: String? = nil
    @Published var freeAiScansUsed: Int = 0
    @Published var proMonthlyCreditsRemaining: Int = 1000
    @Published var permanentCreditsBalance: Int = 0

    var totalAiCreditsRemaining: Int {
        if isProActive {
            return proMonthlyCreditsRemaining + permanentCreditsBalance
        }
        return max(0, Self.freeAiScanLimit - freeAiScansUsed) + permanentCreditsBalance
    }

    private init() {}

    func configureIfNeeded() {
        guard !isRevenueCatConfigured else { return }
        guard let apiKey = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String,
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !apiKey.contains("your_revenuecat") else {
            return
        }
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: apiKey)
        isRevenueCatConfigured = true
    }

    func syncFirebaseUser(_ user: User) async {
        configureIfNeeded()
        guard isRevenueCatConfigured else { return }
        do {
            let (customerInfo, _) = try await Purchases.shared.logIn(user.uid)
            updateFromCustomerInfo(customerInfo)
            if let name = user.displayName { Purchases.shared.attribution.setDisplayName(name) }
            if let email = user.email { Purchases.shared.attribution.setEmail(email) }
            await refreshOfferings()
        } catch {
            billingNotice = nil
        }
    }

    func refreshCustomerInfo() async {
        configureIfNeeded()
        guard isRevenueCatConfigured else { return }
        do {
            let info = try await Purchases.shared.customerInfo()
            updateFromCustomerInfo(info)
            await refreshOfferings()
        } catch {
            // Keep cached status
        }
    }

    func refreshOfferings() async {
        guard isRevenueCatConfigured else { return }
        if let offerings = try? await Purchases.shared.offerings() {
            currentOffering = offerings.current
        }
    }

    func restorePurchases() async {
        guard isRevenueCatConfigured else {
            billingNotice = "Add REVENUECAT_API_KEY in Secrets.xcconfig to restore purchases."
            return
        }
        isBillingBusy = true
        defer { isBillingBusy = false }
        do {
            let info = try await Purchases.shared.restorePurchases()
            updateFromCustomerInfo(info)
            billingNotice = isProActive ? "Family Plus restored!" : "No active Family Plus subscription found."
        } catch {
            billingNotice = error.localizedDescription
        }
    }

    func purchase(package: Package) async {
        guard isRevenueCatConfigured else { return }
        isBillingBusy = true
        defer { isBillingBusy = false }
        do {
            let result = try await Purchases.shared.purchase(package: package)
            if !result.userCancelled {
                updateFromCustomerInfo(result.customerInfo)
                billingNotice = "Welcome to Family Plus!"
            }
        } catch {
            billingNotice = error.localizedDescription
        }
    }

    func logOut() async {
        guard isRevenueCatConfigured else { return }
        _ = try? await Purchases.shared.logOut()
        isProActive = false
        statusSummary = SubscriptionStatusSummary()
    }

    func updateFromCustomerInfo(_ info: CustomerInfo) {
        let ent = info.entitlements[Self.entitlementId]
        let active = ent?.isActive == true
        isProActive = active

        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        let expString = ent?.expirationDate.map { formatter.string(from: $0) }

        statusSummary = SubscriptionStatusSummary(
            isProActive: active,
            activeProductId: ent?.productIdentifier,
            expirationFormatted: expString,
            willRenew: ent?.willRenew ?? false,
            managementURL: info.managementURL,
            originalAppUserId: info.originalAppUserID,
            isPromotional: ent?.periodType == .normal && ent?.store == .promotional,
            isLifetime: active && ent?.expirationDate == nil
        )
    }
}
