import Foundation
import FirebaseFirestore

let defaultCookbookName = "Family Recipes"

enum RecipeCategory: String, CaseIterable, Codable, Identifiable {
    case appetizersSides = "Appetizers & Sides"
    case mainDishes = "Main Dishes"
    case bakingDesserts = "Baking & Desserts"
    case holidaySeasonal = "Holiday & Seasonal"
    case drinksStaples = "Drinks & Staples"

    var id: String { rawValue }
    var displayName: String { rawValue }

    static var defaultDisplayNames: [String] {
        allCases.map(\.displayName)
    }

    static func fromString(_ raw: String?) -> RecipeCategory {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .mainDishes
        }
        return allCases.first {
            $0.displayName.caseInsensitiveCompare(raw) == .orderedSame
        } ?? .mainDishes
    }

    static func normalizeCategoryName(
        _ raw: String?,
        availableCategories: [String] = defaultDisplayNames
    ) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { return RecipeCategory.mainDishes.displayName }
        if let match = availableCategories.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return match
        }
        if let preset = allCases.first(where: { $0.displayName.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return preset.displayName
        }
        return String(trimmed.prefix(60))
    }
}

struct RecipeSection: Identifiable, Hashable, Codable {
    var id: String = UUID().uuidString
    var title: String = ""
    var items: [String] = [""]
}

enum RecipeSectionCodec {
    static let sectionHeaderPrefix = "## "

    static func isSectionHeader(_ entry: String) -> Bool {
        entry.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(sectionHeaderPrefix)
    }

    static func extractSectionTitle(_ entry: String) -> String {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(sectionHeaderPrefix) else { return trimmed }
        return String(trimmed.dropFirst(sectionHeaderPrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatSectionHeader(_ title: String) -> String {
        "\(sectionHeaderPrefix)\(String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)))"
    }

    static func countItems(_ rawEntries: [String]) -> Int {
        rawEntries.filter { entry in
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && !isSectionHeader(trimmed)
        }.count
    }

    static func decodeSections(
        _ rawEntries: [String],
        ensureNonEmptyEditor: Bool = false
    ) -> [RecipeSection] {
        var sections: [RecipeSection] = []
        var currentTitle = ""
        var currentItems: [String] = []

        for raw in rawEntries {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if isSectionHeader(trimmed) {
                if !currentTitle.isEmpty || !currentItems.isEmpty {
                    sections.append(RecipeSection(
                        title: currentTitle,
                        items: ensureNonEmptyEditor && currentItems.isEmpty ? [""] : currentItems
                    ))
                }
                currentTitle = extractSectionTitle(trimmed)
                currentItems = []
            } else {
                currentItems.append(trimmed)
            }
        }

        if !currentTitle.isEmpty || !currentItems.isEmpty {
            sections.append(RecipeSection(
                title: currentTitle,
                items: ensureNonEmptyEditor && currentItems.isEmpty ? [""] : currentItems
            ))
        }

        if ensureNonEmptyEditor && sections.isEmpty {
            return [RecipeSection(title: "", items: [""])]
        }
        return sections
    }

    static func encodeSections(
        _ sections: [RecipeSection],
        maxEntries: Int = 100
    ) -> [String] {
        var out: [String] = []
        for section in sections {
            let cleanTitle = String(section.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
            let cleanItems = section.items
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if cleanItems.isEmpty { continue }
            if !cleanTitle.isEmpty {
                if out.count >= maxEntries { break }
                out.append(formatSectionHeader(cleanTitle))
            }
            for item in cleanItems {
                if out.count >= maxEntries { break }
                out.append(item)
            }
        }
        return out
    }

    static func normalizeFlatEntries(_ rawEntries: [String]) -> [RecipeSection] {
        let converted = rawEntries.map { raw -> String in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if isSectionHeader(trimmed) { return trimmed }
            if looksLikeInlineSectionHeading(trimmed) {
                let clean = String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                return formatSectionHeader(clean)
            }
            return trimmed
        }
        return decodeSections(converted, ensureNonEmptyEditor: true)
    }

    private static func looksLikeInlineSectionHeading(_ entry: String) -> Bool {
        guard entry.hasSuffix(":") else { return false }
        let withoutColon = String(entry.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        if withoutColon.isEmpty || withoutColon.count > 42 { return false }
        if withoutColon.contains(where: { $0.isNumber }) { return false }
        return true
    }
}

enum StepIngredientCodec {
    private static let maxTotalEntries = 300
    private static let maxItemLength = 240

    static func encodeByStep(_ byStep: [Int: [String]]) -> [String] {
        guard !byStep.isEmpty else { return [] }
        var out: [String] = []
        for stepIdx in byStep.keys.sorted() where stepIdx >= 0 {
            var seen = Set<String>()
            for raw in byStep[stepIdx] ?? [] {
                let clean = String(
                    raw.replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .prefix(maxItemLength)
                )
                if clean.isEmpty { continue }
                if seen.insert(clean.lowercased()).inserted {
                    out.append("\(stepIdx)|\(clean)")
                    if out.count >= maxTotalEntries { return out }
                }
            }
        }
        return out
    }

    static func decodeByStep(_ rawEntries: [String]) -> [Int: [String]] {
        guard !rawEntries.isEmpty else { return [:] }
        var grouped: [Int: [String]] = [:]
        for entry in rawEntries {
            guard let sep = entry.firstIndex(of: "|") else { continue }
            let idxPart = entry[..<sep].trimmingCharacters(in: .whitespacesAndNewlines)
            guard let stepIdx = Int(idxPart), stepIdx >= 0 else { continue }
            let item = entry[entry.index(after: sep)...].trimmingCharacters(in: .whitespacesAndNewlines)
            if item.isEmpty { continue }
            var list = grouped[stepIdx] ?? []
            if !list.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) {
                list.append(item)
                grouped[stepIdx] = list
            }
        }
        return grouped
    }

    static func forStep(_ rawEntries: [String], stepIndex: Int) -> [String] {
        guard stepIndex >= 0, !rawEntries.isEmpty else { return [] }
        return decodeByStep(rawEntries)[stepIndex] ?? []
    }
}

enum DietaryCatalog {
    static let standardTags: [String] = [
        "Gluten-Free",
        "Dairy-Free",
        "Vegetarian",
        "Vegan",
        "Nut-Free",
        "Egg-Free",
        "Low-Carb",
        "Low-Sodium"
    ]

    static func normalizeTags(_ rawTags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in rawTags {
            let trimmed = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            if trimmed.isEmpty { continue }
            let canonical = standardTags.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? trimmed
            if seen.insert(canonical.lowercased()).inserted {
                result.append(canonical)
            }
            if result.count >= 20 { break }
        }
        return result
    }
}

struct NutritionEstimate: Codable, Hashable {
    var calories: Int = 0
    var proteinG: Int = 0
    var carbsG: Int = 0
    var fatG: Int = 0
    var fiberG: Int = 0
    var sodiumMg: Int = 0
    var summary: String = ""

    var hasValues: Bool {
        calories > 0 || proteinG > 0 || carbsG > 0 || fatG > 0 || fiberG > 0 || sodiumMg > 0
    }
}

struct AdaptedRecipeResult: Hashable {
    var title: String
    var servings: String = ""
    var targetRestrictions: [String]
    var ingredientSections: [RecipeSection]
    var instructionSections: [RecipeSection]
    var dietaryTags: [String]
    var nutrition: NutritionEstimate
    var adaptationNotes: String
    var prepTime: String = ""
    var cookTime: String = ""
    var stepIngredients: [String] = []
}

func normalizeCookbookNames(
    _ rawNames: [String],
    fallback: String = defaultCookbookName
) -> [String] {
    var seen = Set<String>()
    var result: [String] = []
    for raw in rawNames {
        let clean = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        if !clean.isEmpty && seen.insert(clean.lowercased()).inserted {
            result.append(clean)
        }
        if result.count >= 30 { break }
    }
    if result.isEmpty {
        let trimmedFallback = String(fallback.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        return [trimmedFallback.isEmpty ? defaultCookbookName : trimmedFallback]
    }
    return result
}

struct Recipe: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var userId: String = ""
    var sharedCookbookId: String = ""
    var originRecipeId: String = ""
    var title: String = ""
    var category: String = RecipeCategory.mainDishes.displayName
    var contributor: String = ""
    var prepTime: String = ""
    var cookTime: String = ""
    var servings: String = ""
    var ingredients: [String] = []
    var instructions: [String] = []
    var stepIngredients: [String] = []
    var familyNotes: String = ""
    var photoCount: Int = 0
    var coverThumbnailBase64: String = ""
    var photoFilenames: [String] = []
    var photoIds: [String] = []
    var cookbookName: String = defaultCookbookName
    var cookbookNames: [String] = []
    var dietaryTags: [String] = []
    var nutritionCalories: Int = 0
    var nutritionProteinG: Int = 0
    var nutritionCarbsG: Int = 0
    var nutritionFatG: Int = 0
    var nutritionFiberG: Int = 0
    var nutritionSodiumMg: Int = 0
    var nutritionSummary: String = ""
    var createdAt: Date? = nil
    var updatedAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }

    var effectiveCookbookNames: [String] {
        normalizeCookbookNames(cookbookNames + [cookbookName])
    }

    var effectiveCookbookName: String {
        effectiveCookbookNames.first ?? defaultCookbookName
    }

    func belongsToCookbook(_ target: String) -> Bool {
        let cleanTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTarget.isEmpty else { return false }
        return effectiveCookbookNames.contains { $0.caseInsensitiveCompare(cleanTarget) == .orderedSame }
    }

    var isSharedRecipe: Bool {
        !sharedCookbookId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var nutritionEstimate: NutritionEstimate {
        NutritionEstimate(
            calories: max(0, nutritionCalories),
            proteinG: max(0, nutritionProteinG),
            carbsG: max(0, nutritionCarbsG),
            fatG: max(0, nutritionFatG),
            fiberG: max(0, nutritionFiberG),
            sodiumMg: max(0, nutritionSodiumMg),
            summary: nutritionSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    func logicalGroupKey(byId: [String: Recipe]) -> String {
        var current = self
        var visited = Set<String>()
        if !current.id.isEmpty { visited.insert(current.id) }
        for _ in 0..<5 {
            let origin = current.originRecipeId.trimmingCharacters(in: .whitespacesAndNewlines)
            if origin.isEmpty {
                return current.id.isEmpty ? "\(current.sharedCookbookId):\(current.title)" : current.id
            }
            if let parent = byId[origin], visited.insert(parent.id).inserted {
                current = parent
            } else {
                return origin
            }
        }
        return current.id.isEmpty ? "\(current.sharedCookbookId):\(current.title)" : current.id
    }
}

func deduplicateRecipesForAllView(_ recipes: [Recipe]) -> [Recipe] {
    guard recipes.count > 1 else { return recipes }
    var byId: [String: Recipe] = [:]
    for recipe in recipes where !recipe.id.isEmpty {
        byId[recipe.id] = recipe
    }
    let grouped = Dictionary(grouping: recipes) { $0.logicalGroupKey(byId: byId) }
    return grouped.values.compactMap { group in
        guard !group.isEmpty else { return nil }
        if group.count == 1 { return group[0] }
        var primary = group.first(where: { !$0.isSharedRecipe }) ?? group[0]
        let mergedCookbooks = normalizeCookbookNames(group.flatMap(\.effectiveCookbookNames))
        primary.cookbookName = mergedCookbooks.first ?? defaultCookbookName
        primary.cookbookNames = mergedCookbooks
        return primary
    }
}

func computeCookbookCounts(_ recipes: [Recipe]) -> [String: Int] {
    guard !recipes.isEmpty else { return [:] }
    var byId: [String: Recipe] = [:]
    for recipe in recipes where !recipe.id.isEmpty {
        byId[recipe.id] = recipe
    }
    let grouped = Dictionary(grouping: recipes) { $0.logicalGroupKey(byId: byId) }
    var counts: [String: Int] = [:]
    for group in grouped.values {
        let cookbooksLower = Set(group.flatMap(\.effectiveCookbookNames).map { $0.lowercased() })
        for cb in cookbooksLower {
            counts[cb, default: 0] += 1
        }
    }
    return counts
}

struct RecipePhoto: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var userId: String = ""
    var sharedCookbookId: String = ""
    var recipeId: String = ""
    var filename: String = ""
    var label: String = ""
    var imageBase64: String = ""
    var sortOrder: Int = 0
    var createdAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }
}

struct CookbookPreferences: Codable {
    var userId: String = ""
    var customCategories: [String] = []
    var cookbooks: [String] = []
    var updatedAt: Date? = nil
}

struct SharedCookbook: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var name: String = ""
    var description: String = ""
    var ownerId: String = ""
    var hostUserId: String = ""
    var ownerName: String = ""
    var inviteCode: String = ""
    var memberUids: [String] = []
    var memberUserIds: [String] = []
    var memberCount: Int = 1
    var recipeIds: [String] = []
    var lastInviteCode: String = ""
    var sharingEnabled: Bool = true
    var isHostPremium: Bool = true
    var createdAt: Date? = nil
    var updatedAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }

    var effectiveHostUserId: String {
        hostUserId.isEmpty ? ownerId : hostUserId
    }

    var effectiveMemberUserIds: [String] {
        let base = memberUserIds.isEmpty ? memberUids : memberUserIds
        return Array(NSOrderedSet(array: base)) as? [String] ?? base
    }

    var effectiveMemberCount: Int {
        max(memberCount, effectiveMemberUserIds.count)
    }

    func isEffectivelyHostPremium(currentUserId: String, isCurrentUserPremium: Bool) -> Bool {
        if effectiveHostUserId == currentUserId {
            return isCurrentUserPremium
        }
        return isHostPremium
    }

    func isReadOnlyDueToHostDowngrade(currentUserId: String = "", isCurrentUserPremium: Bool = true) -> Bool {
        if currentUserId.isEmpty { return !isHostPremium }
        return !isEffectivelyHostPremium(currentUserId: currentUserId, isCurrentUserPremium: isCurrentUserPremium)
    }

    func isActiveCollaborative(currentUserId: String = "", isCurrentUserPremium: Bool = true) -> Bool {
        sharingEnabled && !isReadOnlyDueToHostDowngrade(currentUserId: currentUserId, isCurrentUserPremium: isCurrentUserPremium)
    }
}

struct SharedCookbookMember: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var userId: String = ""
    var displayName: String = ""
    var role: String = "editor"
    var joinedAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }
}

struct CookbookInvite: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var cookbookId: String = ""
    var cookbookName: String = ""
    var ownerId: String = ""
    var ownerName: String = ""
    var active: Bool = true
    var createdAt: Date? = nil
    var updatedAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }
}

struct UserAiUsage: Codable {
    var userId: String = ""
    var freeAiScansUsed: Int = 0
    var proAiCreditsUsed: Int = 0
    var proAiCreditsMonth: Int = 0
    var updatedAt: Date? = nil
}

struct MonthlyAiCreditUsage: Hashable {
    var creditsUsed: Int = 0
    var creditLimit: Int = 1000
    var monthKey: Int = 0
    var nextResetDateLabel: String = ""

    var creditsRemaining: Int {
        min(creditLimit, max(0, creditLimit - creditsUsed))
    }
}

struct UserAccountSubscription: Codable, Equatable {
    var userId: String = ""
    var proActive: Bool = false
    var willRenew: Bool = false
    var activeProductId: String = ""
    var entitlementId: String = "recipe_vault_pro"
    var store: String = ""
    var originalAppUserId: String = ""
    var expiresAtMillis: Int64 = 0
    var latestPurchaseAtMillis: Int64 = 0
    var testCancelledAtMillis: Int64 = 0
    var updatedAt: Date? = nil
}

enum SubscriptionPolicy {
    static let sharedDowngradeReadOnlyBanner =
        "This shared cookbook is currently read-only because the host’s Family Plus plan ended. All recipes remain safe to view."
}

struct AppNotification: Identifiable, Codable, Hashable {
    @DocumentID var docId: String?
    var idStorage: String = UUID().uuidString
    var title: String = ""
    var message: String = ""
    var body: String = ""
    var active: Bool = true
    var targetUserId: String = ""
    var expiresAt: Date? = nil
    var createdAt: Date? = nil

    var id: String {
        if let docId, !docId.isEmpty { return docId }
        return idStorage
    }

    var effectiveTitle: String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Family Recipe Vault" : clean
    }

    var effectiveBody: String {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return msg.isEmpty ? body.trimmingCharacters(in: .whitespacesAndNewlines) : msg
    }

    func isEligibleForUser(_ userId: String, now: Date = Date()) -> Bool {
        guard active else { return false }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && effectiveBody.isEmpty {
            return false
        }
        let target = targetUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty && target != userId { return false }
        if let expiresAt, expiresAt <= now { return false }
        return true
    }
}

struct PendingPhoto: Identifiable, Hashable {
    let localId: String
    var existingPhotoId: String? = nil
    var filename: String
    var label: String
    var imageBase64: String
    var thumbnailBase64: String
    var previewData: Data

    var id: String { localId }
}

struct RecipeDraft: Hashable {
    var title: String = ""
    var category: String = RecipeCategory.mainDishes.displayName
    var cookbookName: String = defaultCookbookName
    var cookbookNames: [String] = [defaultCookbookName]
    var contributor: String = ""
    var prepTime: String = ""
    var cookTime: String = ""
    var servings: String = ""
    var ingredientSections: [RecipeSection] = [RecipeSection()]
    var instructionSections: [RecipeSection] = [RecipeSection()]
    var stepIngredients: [String] = []
    var familyNotes: String = ""
    var dietaryTags: [String] = []
    var nutrition: NutritionEstimate = NutritionEstimate()

    var effectiveCookbookNames: [String] {
        normalizeCookbookNames(cookbookNames + [cookbookName])
    }

    var effectiveCookbookName: String {
        effectiveCookbookNames.first ?? defaultCookbookName
    }
}

enum AiModelPreference: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case gemini38Flash = "gemini-3.8-flash"
    case gemini35FlashLite = "gemini-3.5-flash-lite"
    case gemini4Hydrogen = "gemini-4-hydrogen"
    case gemini36Flash = "gemini-3.6-flash"
    case gemini31FlashLite = "gemini-3.1-flash-lite"
    case gemma4 = "gemma-4-31b-it"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto"
        case .gemini38Flash: return "3.8 Flash"
        case .gemini35FlashLite: return "3.5 Flash Lite"
        case .gemini4Hydrogen: return "4 Hydrogen"
        case .gemini36Flash: return "3.6 Flash"
        case .gemini31FlashLite: return "3.1 Flash Lite"
        case .gemma4: return "Gemma 4"
        }
    }

    var subtitle: String {
        switch self {
        case .auto: return "Standard: Gemini 3.5 Flash Lite"
        case .gemini38Flash: return "Fast multimodal transcription & structured recipe accuracy"
        case .gemini35FlashLite: return "Ultra-fast, lightweight parsing and nutrition checks"
        case .gemini4Hydrogen: return "Flagship intelligence for complex cursive cards & adaptations"
        case .gemini36Flash: return "Balanced Flash speed and detail"
        case .gemini31FlashLite: return "Compact Flash-Lite option for quick scans"
        case .gemma4: return "Open-weights Gemma 4 (31B) multimodal model"
        }
    }

    var modelId: String? {
        self == .auto ? nil : rawValue
    }

    static func fromId(_ id: String?) -> AiModelPreference {
        guard let id else { return .auto }
        return AiModelPreference(rawValue: id) ?? .auto
    }
}

enum DarkModePreference: String, CaseIterable, Codable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    static func fromId(_ id: String?) -> DarkModePreference {
        guard let id else { return .system }
        return DarkModePreference(rawValue: id) ?? .system
    }
}

struct AppearanceSettings: Codable, Equatable {
    var primaryHex: String = "#B35029"
    var accentHex: String = "#4B6B53"
    var fontPairing: FontPairing = .heirloomEditorial
    var useMonospaceMetadata: Bool = true
    var darkModePreference: DarkModePreference = .system
    var aiModelPreference: AiModelPreference = .gemini35FlashLite
    var cookIngredientsWithSteps: Bool = true
}

func validateCookbookRename(
    oldName: String,
    proposedName: String,
    existingCookbooks: [String]
) -> String? {
    let cleanOld = oldName.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanNew = String(proposedName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    if cleanOld.caseInsensitiveCompare(defaultCookbookName) == .orderedSame {
        return "\"\(defaultCookbookName)\" is the default cookbook and cannot be renamed."
    }
    if cleanNew.isEmpty {
        return "Enter a cookbook name."
    }
    if cleanNew.caseInsensitiveCompare(defaultCookbookName) == .orderedSame {
        return "\"\(defaultCookbookName)\" is reserved for the default cookbook."
    }
    if existingCookbooks.contains(where: {
        $0.caseInsensitiveCompare(cleanOld) != .orderedSame &&
        $0.caseInsensitiveCompare(cleanNew) == .orderedSame
    }) {
        return "A cookbook named \"\(cleanNew)\" already exists."
    }
    return nil
}
