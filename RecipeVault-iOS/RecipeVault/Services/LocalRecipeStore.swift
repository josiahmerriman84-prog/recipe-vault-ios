import Foundation

actor LocalRecipeStore {
    private let fileManager = FileManager.default
    private let rootURL: URL

    struct LocalVaultSnapshot: Codable {
        var recipes: [Recipe] = []
        var photosByRecipeId: [String: [RecipePhoto]] = [:]
        var pendingMigrationIds: Set<String> = []
        var downloadedOfflineIds: Set<String> = []
    }

    init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.rootURL = appSupport.appendingPathComponent("RecipeVaultLocal", isDirectory: true)
        try? fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    private func snapshotURL(for userId: String) -> URL {
        let safeUser = userId.isEmpty ? "anonymous" : userId.replacingOccurrences(of: "/", with: "_")
        return rootURL.appendingPathComponent("vault_\(safeUser).json")
    }

    func loadSnapshot(userId: String) -> LocalVaultSnapshot {
        let url = snapshotURL(for: userId)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LocalVaultSnapshot.self, from: data) else {
            return LocalVaultSnapshot()
        }
        return decoded
    }

    func saveSnapshot(_ snapshot: LocalVaultSnapshot, userId: String) {
        let url = snapshotURL(for: userId)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func upsertRecipe(_ recipe: Recipe, photos: [RecipePhoto] = [], userId: String, markOfflineDownloaded: Bool = true, markPendingMigration: Bool = false) {
        var snapshot = loadSnapshot(userId: userId)
        if let idx = snapshot.recipes.firstIndex(where: { $0.id == recipe.id }) {
            snapshot.recipes[idx] = recipe
        } else {
            snapshot.recipes.insert(recipe, at: 0)
        }
        if !photos.isEmpty {
            snapshot.photosByRecipeId[recipe.id] = photos
        }
        if markOfflineDownloaded {
            snapshot.downloadedOfflineIds.insert(recipe.id)
        }
        if markPendingMigration {
            snapshot.pendingMigrationIds.insert(recipe.id)
        }
        saveSnapshot(snapshot, userId: userId)
    }

    func deleteRecipe(recipeId: String, userId: String) {
        var snapshot = loadSnapshot(userId: userId)
        snapshot.recipes.removeAll { $0.id == recipeId }
        snapshot.photosByRecipeId.removeValue(forKey: recipeId)
        snapshot.downloadedOfflineIds.remove(recipeId)
        snapshot.pendingMigrationIds.remove(recipeId)
        saveSnapshot(snapshot, userId: userId)
    }

    func markMigrated(recipeId: String, userId: String) {
        var snapshot = loadSnapshot(userId: userId)
        snapshot.pendingMigrationIds.remove(recipeId)
        saveSnapshot(snapshot, userId: userId)
    }

    func clearAll(userId: String) {
        try? fileManager.removeItem(at: snapshotURL(for: userId))
    }
}
