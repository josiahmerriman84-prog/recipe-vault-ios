import FirebaseFirestore
import Foundation
import SwiftUI
import UIKit

struct CookbookFilterState: Hashable {
    var searchQuery: String = ""
    var selectedCookbook: String? = nil
    var selectedCategory: String? = nil
    var selectedDietaryTags: Set<String> = []
    var selectedContributor: String? = nil
    var offlineOnly: Bool = false

    var hasActiveFilters: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        selectedCookbook != nil ||
        selectedCategory != nil ||
        !selectedDietaryTags.isEmpty ||
        selectedContributor != nil ||
        offlineOnly
    }
}

@MainActor
final class RecipeVaultViewModel: ObservableObject {
    @Published var personalRecipes: [Recipe] = []
    @Published var sharedRecipesByCookbookId: [String: [Recipe]] = [:]
    @Published var sharedCookbooks: [SharedCookbook] = []
    @Published var customCookbooks: [String] = []
    @Published var customCategories: [String] = []
    @Published var filterState: CookbookFilterState = CookbookFilterState()
    @Published var batchImportState: BatchImportState = BatchImportState()
    @Published var activeAnnouncements: [AppNotification] = []
    @Published var dismissedAnnouncementIds: Set<String> = []
    @Published var downloadedOfflineIds: Set<String> = []
    @Published var pendingOfflineMigrationCount: Int = 0
    @Published var statusBannerMessage: String? = nil
    @Published var cloudSyncWarning: String? = nil
    @Published var isSyncing: Bool = false
    @Published var showAiLimitPrompt: Bool = false

    let currentUserId: String
    let repository: RecipeRepository
    let localStore: LocalRecipeStore
    let visionExtractor: RecipeVisionExtractor
    let subscriptionManager: SubscriptionManager
    let preferencesStore: AppearancePreferencesStore

    private var personalListener: ListenerRegistration?
    private var sharedCookbooksListener: ListenerRegistration?
    private var sharedRecipeListeners: [String: ListenerRegistration] = [:]
    private var batchQueueTask: Task<Void, Never>?

    init(
        currentUserId: String,
        repository: RecipeRepository = RecipeRepository(),
        localStore: LocalRecipeStore = LocalRecipeStore(),
        visionExtractor: RecipeVisionExtractor = RecipeVisionExtractor(),
        subscriptionManager: SubscriptionManager = .shared,
        preferencesStore: AppearancePreferencesStore
    ) {
        self.currentUserId = currentUserId
        self.repository = repository
        self.localStore = localStore
        self.visionExtractor = visionExtractor
        self.subscriptionManager = subscriptionManager
        self.preferencesStore = preferencesStore
        startListeners()
        Task { await loadInitialLocalAndMeta() }
    }

    deinit {
        personalListener?.remove()
        sharedCookbooksListener?.remove()
        sharedRecipeListeners.values.forEach { $0.remove() }
    }

    // MARK: - Computed Properties

    var allCombinedRecipes: [Recipe] {
        personalRecipes + sharedRecipesByCookbookId.values.flatMap { $0 }
    }

    var deduplicatedAllRecipes: [Recipe] {
        deduplicateRecipesForAllView(allCombinedRecipes)
    }

    var cookbookCounts: [String: Int] {
        computeCookbookCounts(allCombinedRecipes)
    }

    var availableCookbooks: [String] {
        let base = [defaultCookbookName] + customCookbooks + sharedCookbooks.map(\.name) + allCombinedRecipes.flatMap(\.effectiveCookbookNames)
        return normalizeCookbookNames(base)
    }

    var availableCategories: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for cat in RecipeCategory.defaultDisplayNames + customCategories {
            let trimmed = cat.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && seen.insert(trimmed.lowercased()).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    var availableDietaryTags: [String] {
        let fromRecipes = allCombinedRecipes.flatMap(\.dietaryTags)
        return DietaryCatalog.normalizeTags(DietaryCatalog.standardTags + fromRecipes)
    }

    var availableContributors: [String] {
        let names = allCombinedRecipes.map { $0.contributor.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Array(Set(names)).sorted()
    }

    var filteredRecipes: [Recipe] {
        let base: [Recipe]
        if let selectedCB = filterState.selectedCookbook {
            if let shared = sharedCookbooks.first(where: { $0.name.caseInsensitiveCompare(selectedCB) == .orderedSame }) {
                base = sharedRecipesByCookbookId[shared.id] ?? []
            } else {
                base = allCombinedRecipes.filter { $0.belongsToCookbook(selectedCB) }
            }
        } else {
            base = deduplicatedAllRecipes
        }

        let query = filterState.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return base.filter { recipe in
            if filterState.offlineOnly && !downloadedOfflineIds.contains(recipe.id) {
                return false
            }
            if let cat = filterState.selectedCategory,
               recipe.category.caseInsensitiveCompare(cat) != .orderedSame {
                return false
            }
            if !filterState.selectedDietaryTags.isEmpty {
                let recipeTags = Set(recipe.dietaryTags.map { $0.lowercased() })
                let required = filterState.selectedDietaryTags.map { $0.lowercased() }
                if !required.allSatisfy({ recipeTags.contains($0) }) { return false }
            }
            if let contrib = filterState.selectedContributor,
               recipe.contributor.caseInsensitiveCompare(contrib) != .orderedSame {
                return false
            }
            if !query.isEmpty {
                let hay = ([recipe.title, recipe.contributor, recipe.category, recipe.familyNotes] + recipe.ingredients)
                    .joined(separator: " ")
                    .lowercased()
                if !hay.contains(query) { return false }
            }
            return true
        }
    }

    var visibleAnnouncements: [AppNotification] {
        activeAnnouncements.filter { !dismissedAnnouncementIds.contains($0.id) }
    }

    // MARK: - Listeners & Loading

    func startListeners() {
        isSyncing = true
        personalListener?.remove()
        personalListener = repository.listenPersonalRecipes(
            userId: currentUserId,
            onUpdate: { [weak self] recipes in
                guard let self else { return }
                self.personalRecipes = recipes
                self.isSyncing = false
                self.cloudSyncWarning = nil
                Task {
                    for r in recipes {
                        await self.localStore.upsertRecipe(r, userId: self.currentUserId, markOfflineDownloaded: false)
                    }
                }
            },
            onError: { [weak self] error in
                self?.isSyncing = false
                self?.cloudSyncWarning = "Cloud sync paused: \(error.localizedDescription)"
            }
        )

        sharedCookbooksListener?.remove()
        sharedCookbooksListener = repository.listenSharedCookbooks(userId: currentUserId) { [weak self] cookbooks in
            guard let self else { return }
            self.sharedCookbooks = cookbooks
            self.syncSharedRecipeListeners(cookbooks: cookbooks)
        }
    }

    private func syncSharedRecipeListeners(cookbooks: [SharedCookbook]) {
        let activeIds = Set(cookbooks.map(\.id))
        for (id, listener) in sharedRecipeListeners where !activeIds.contains(id) {
            listener.remove()
            sharedRecipeListeners.removeValue(forKey: id)
            sharedRecipesByCookbookId.removeValue(forKey: id)
        }
        for cb in cookbooks where sharedRecipeListeners[cb.id] == nil {
            sharedRecipeListeners[cb.id] = repository.listenSharedRecipes(cookbookId: cb.id) { [weak self] recipes in
                self?.sharedRecipesByCookbookId[cb.id] = recipes
            }
        }
    }

    private func loadInitialLocalAndMeta() async {
        let snapshot = await localStore.loadSnapshot(userId: currentUserId)
        if personalRecipes.isEmpty && !snapshot.recipes.isEmpty {
            personalRecipes = snapshot.recipes
        }
        downloadedOfflineIds = snapshot.downloadedOfflineIds
        pendingOfflineMigrationCount = snapshot.pendingMigrationIds.count

        if let prefs = try? await repository.fetchPreferences(userId: currentUserId) {
            customCookbooks = prefs.cookbooks
            customCategories = prefs.customCategories
        }
        if let usage = try? await repository.fetchAiUsage(userId: currentUserId) {
            subscriptionManager.freeAiScansUsed = usage.freeAiScansUsed
        }
        if let notices = try? await repository.fetchActiveAnnouncements(userId: currentUserId) {
            activeAnnouncements = notices
        }
    }

    // MARK: - Recipe CRUD

    func saveRecipe(draft: RecipeDraft, existingId: String?, photos: [PendingPhoto], sharedCookbookId: String = "") async throws -> String {
        let recipe = Recipe(
            docId: existingId,
            idStorage: existingId ?? UUID().uuidString,
            userId: currentUserId,
            sharedCookbookId: sharedCookbookId,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            category: draft.category,
            contributor: draft.contributor.trimmingCharacters(in: .whitespacesAndNewlines),
            prepTime: draft.prepTime.trimmingCharacters(in: .whitespacesAndNewlines),
            cookTime: draft.cookTime.trimmingCharacters(in: .whitespacesAndNewlines),
            servings: draft.servings.trimmingCharacters(in: .whitespacesAndNewlines),
            ingredients: RecipeSectionCodec.encodeSections(draft.ingredientSections),
            instructions: RecipeSectionCodec.encodeSections(draft.instructionSections),
            stepIngredients: draft.stepIngredients,
            familyNotes: draft.familyNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            photoCount: photos.count,
            coverThumbnailBase64: photos.first?.thumbnailBase64 ?? "",
            photoFilenames: photos.map(\.filename),
            cookbookName: draft.effectiveCookbookName,
            cookbookNames: draft.effectiveCookbookNames,
            dietaryTags: draft.dietaryTags,
            nutritionCalories: draft.nutrition.calories,
            nutritionProteinG: draft.nutrition.proteinG,
            nutritionCarbsG: draft.nutrition.carbsG,
            nutritionFatG: draft.nutrition.fatG,
            nutritionFiberG: draft.nutrition.fiberG,
            nutritionSodiumMg: draft.nutrition.sodiumMg,
            nutritionSummary: draft.nutrition.summary
        )

        if !sharedCookbookId.isEmpty {
            return try await repository.saveSharedRecipe(recipe, photos: photos, sharedCookbookId: sharedCookbookId, userId: currentUserId)
        } else {
            do {
                let savedId = try await repository.savePersonalRecipe(recipe, photos: photos, userId: currentUserId)
                await localStore.upsertRecipe(recipe, userId: currentUserId, markOfflineDownloaded: true, markPendingMigration: false)
                downloadedOfflineIds.insert(savedId)
                return savedId
            } catch {
                await localStore.upsertRecipe(recipe, userId: currentUserId, markOfflineDownloaded: true, markPendingMigration: true)
                downloadedOfflineIds.insert(recipe.id)
                pendingOfflineMigrationCount += 1
                if !personalRecipes.contains(where: { $0.id == recipe.id }) {
                    personalRecipes.insert(recipe, at: 0)
                }
                return recipe.id
            }
        }
    }

    func deleteRecipe(_ recipe: Recipe) async {
        do {
            try await repository.deletePersonalRecipe(userId: currentUserId, recipeId: recipe.id)
        } catch {
            statusBannerMessage = "Could not delete from cloud: \(error.localizedDescription)"
        }
        await localStore.deleteRecipe(recipeId: recipe.id, userId: currentUserId)
        personalRecipes.removeAll { $0.id == recipe.id }
        downloadedOfflineIds.remove(recipe.id)
    }

    func downloadRecipeForOffline(_ recipe: Recipe) async {
        let photos = (try? await repository.fetchPhotos(userId: currentUserId, recipeId: recipe.id, sharedCookbookId: recipe.sharedCookbookId)) ?? []
        await localStore.upsertRecipe(recipe, photos: photos, userId: currentUserId, markOfflineDownloaded: true)
        downloadedOfflineIds.insert(recipe.id)
        statusBannerMessage = "\"\(recipe.title)\" saved for offline cooking."
    }

    func clearFilters() {
        filterState = CookbookFilterState()
    }

    func addCustomCookbook(_ name: String) async {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !clean.isEmpty else { return }
        if !customCookbooks.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            customCookbooks.append(clean)
            try? await repository.savePreferences(CookbookPreferences(userId: currentUserId, customCategories: customCategories, cookbooks: customCookbooks), userId: currentUserId)
        }
    }

    func addCustomCategory(_ name: String) async {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !clean.isEmpty else { return }
        if !customCategories.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
            customCategories.append(clean)
            try? await repository.savePreferences(CookbookPreferences(userId: currentUserId, customCategories: customCategories, cookbooks: customCookbooks), userId: currentUserId)
        }
    }

    // MARK: - AI Quota Check

    func canUseAiFeature() -> Bool {
        if subscriptionManager.isProActive { return true }
        if subscriptionManager.totalAiCreditsRemaining > 0 { return true }
        showAiLimitPrompt = true
        return false
    }

    func recordAiUsage() async {
        if !subscriptionManager.isProActive {
            subscriptionManager.freeAiScansUsed += 1
            try? await repository.incrementFreeAiScan(userId: currentUserId)
        } else if subscriptionManager.proMonthlyCreditsRemaining > 0 {
            subscriptionManager.proMonthlyCreditsRemaining -= 1
        }
    }

    // MARK: - Batch Photo Import

    func enqueueBatchImages(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        guard canUseAiFeature() else { return }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("BatchImport", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        var newJobs: [BatchImportJob] = []
        let startIndex = batchImportState.jobs.count + 1
        for (offset, img) in images.enumerated() {
            let fileURL = tempDir.appendingPathComponent("\(UUID().uuidString).jpg")
            if let data = img.jpegData(compressionQuality: 0.85) {
                try? data.write(to: fileURL)
            }
            let thumb = ImageUtils.thumbnailBase64(img)
            let job = BatchImportJob(
                stagedImageURLs: [fileURL],
                thumbnailBase64: thumb,
                filename: "recipe_card_\(startIndex + offset).jpg",
                sourceIndex: startIndex + offset,
                targetCookbooks: [batchImportState.targetCookbookName],
                contributor: batchImportState.defaultContributor,
                autoSave: batchImportState.autoSaveToCookbook
            )
            newJobs.append(job)
        }
        batchImportState.jobs.append(contentsOf: newJobs)
        batchImportState.isSheetVisible = true
        processBatchQueueIfNeeded()
    }

    func processBatchQueueIfNeeded() {
        guard batchQueueTask == nil else { return }
        batchQueueTask = Task {
            defer { batchQueueTask = nil }
            while let idx = batchImportState.jobs.firstIndex(where: { $0.status == .queued }) {
                var job = batchImportState.jobs[idx]
                job.status = .extracting
                batchImportState.jobs[idx] = job

                let loadedImages = job.stagedImageURLs.compactMap { url -> UIImage? in
                    guard let data = try? Data(contentsOf: url) else { return nil }
                    return UIImage(data: data)
                }

                do {
                    var draft = try await visionExtractor.extractRecipe(
                        from: loadedImages,
                        availableCategories: availableCategories,
                        targetCookbooks: job.targetCookbooks,
                        modelPreference: preferencesStore.appearance.aiModelPreference
                    )
                    if !job.contributor.isEmpty && draft.contributor.isEmpty {
                        draft.contributor = job.contributor
                    }
                    await recordAiUsage()

                    if job.autoSave {
                        job.status = .saving
                        job.extractedDraft = draft
                        batchImportState.jobs[idx] = job

                        let pendingPhotos: [PendingPhoto] = loadedImages.enumerated().compactMap { i, img in
                            guard let compressed = ImageUtils.compressToBase64(img) else { return nil }
                            return PendingPhoto(
                                localId: UUID().uuidString,
                                filename: "card_\(i + 1).jpg",
                                label: i == 0 ? "Front" : "Page \(i + 1)",
                                imageBase64: compressed.base64,
                                thumbnailBase64: ImageUtils.thumbnailBase64(img),
                                previewData: compressed.data
                            )
                        }
                        let savedId = try await saveRecipe(draft: draft, existingId: nil, photos: pendingPhotos)
                        job.savedRecipeId = savedId
                        job.status = .saved
                    } else {
                        job.extractedDraft = draft
                        job.status = .readyForReview
                    }
                } catch {
                    job.status = .failed
                    job.errorMessage = error.localizedDescription
                }
                batchImportState.jobs[idx] = job
            }
        }
    }

    func retryFailedBatchJobs() {
        for idx in batchImportState.jobs.indices where batchImportState.jobs[idx].status == .failed {
            batchImportState.jobs[idx].status = .queued
            batchImportState.jobs[idx].errorMessage = nil
        }
        processBatchQueueIfNeeded()
    }

    func clearCompletedBatchJobs() {
        batchImportState.jobs.removeAll { $0.status == .saved || $0.status == .readyForReview }
    }

    // MARK: - Family Sharing Actions

    func createSharedCookbook(name: String, description: String) async throws -> SharedCookbook {
        let userName = AuthManagerNameFallback()
        return try await repository.createSharedCookbook(
            name: name,
            description: description,
            ownerId: currentUserId,
            ownerName: userName,
            isHostPremium: subscriptionManager.isProActive
        )
    }

    private func AuthManagerNameFallback() -> String {
        FirebaseAuth.Auth.auth().currentUser?.displayName ?? "Family Host"
    }
}
