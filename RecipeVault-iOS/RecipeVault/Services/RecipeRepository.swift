import FirebaseCore
import FirebaseFirestore
import Foundation

final class RecipeRepository {
    let db: Firestore

    init(databaseId: String = "ai-studio-android-recipeva-f9ed827d-8a20-4173-965b-49db9d8c8e0d") {
        if let app = FirebaseApp.app() {
            self.db = Firestore.firestore(app: app, database: databaseId)
        } else {
            self.db = Firestore.firestore()
        }
    }

    // MARK: - Personal Recipes

    func listenPersonalRecipes(userId: String, onUpdate: @escaping ([Recipe]) -> Void, onError: @escaping (Error) -> Void) -> ListenerRegistration {
        db.collection("users").document(userId).collection("recipes")
            .order(by: "updatedAt", descending: true)
            .addSnapshotListener { snapshot, error in
                if let error {
                    onError(error)
                    return
                }
                let recipes = snapshot?.documents.compactMap { try? $0.data(as: Recipe.self) } ?? []
                onUpdate(recipes)
            }
    }

    func savePersonalRecipe(_ recipe: Recipe, photos: [PendingPhoto], userId: String) async throws -> String {
        let recipesRef = db.collection("users").document(userId).collection("recipes")
        let docRef = recipe.id.isEmpty ? recipesRef.document() : recipesRef.document(recipe.id)
        var toSave = recipe
        toSave.docId = docRef.documentID
        toSave.userId = userId
        toSave.photoCount = photos.count
        toSave.coverThumbnailBase64 = photos.first?.thumbnailBase64 ?? recipe.coverThumbnailBase64
        toSave.photoFilenames = photos.map(\.filename)
        toSave.updatedAt = Date()
        if toSave.createdAt == nil { toSave.createdAt = Date() }

        try docRef.setData(from: toSave, merge: true)

        // Sync photos subcollection
        let photosRef = docRef.collection("photos")
        for (idx, photo) in photos.enumerated() {
            let pDoc = photo.existingPhotoId.flatMap { $0.isEmpty ? nil : photosRef.document($0) } ?? photosRef.document()
            let pModel = RecipePhoto(
                docId: pDoc.documentID,
                userId: userId,
                recipeId: docRef.documentID,
                filename: photo.filename,
                label: photo.label,
                imageBase64: photo.imageBase64,
                sortOrder: idx,
                createdAt: Date()
            )
            try pDoc.setData(from: pModel, merge: true)
        }
        return docRef.documentID
    }

    func fetchPhotos(userId: String, recipeId: String, sharedCookbookId: String = "") async throws -> [RecipePhoto] {
        let collection: CollectionReference
        if sharedCookbookId.isEmpty {
            collection = db.collection("users").document(userId).collection("recipes").document(recipeId).collection("photos")
        } else {
            collection = db.collection("sharedCookbooks").document(sharedCookbookId).collection("recipes").document(recipeId).collection("photos")
        }
        let snap = try await collection.order(by: "sortOrder").getDocuments()
        return snap.documents.compactMap { try? $0.data(as: RecipePhoto.self) }
    }

    func deletePersonalRecipe(userId: String, recipeId: String) async throws {
        let docRef = db.collection("users").document(userId).collection("recipes").document(recipeId)
        let photosSnap = try await docRef.collection("photos").getDocuments()
        for doc in photosSnap.documents {
            try await doc.reference.delete()
        }
        try await docRef.delete()
    }

    // MARK: - Preferences

    func fetchPreferences(userId: String) async throws -> CookbookPreferences {
        let doc = try await db.collection("users").document(userId).collection("meta").document("preferences").getDocument()
        return (try? doc.data(as: CookbookPreferences.self)) ?? CookbookPreferences(userId: userId)
    }

    func savePreferences(_ prefs: CookbookPreferences, userId: String) async throws {
        var toSave = prefs
        toSave.userId = userId
        toSave.updatedAt = Date()
        try db.collection("users").document(userId).collection("meta").document("preferences").setData(from: toSave, merge: true)
    }

    // MARK: - Shared Family Cookbooks

    func listenSharedCookbooks(userId: String, onUpdate: @escaping ([SharedCookbook]) -> Void) -> ListenerRegistration {
        db.collection("sharedCookbooks")
            .whereField("memberUserIds", arrayContains: userId)
            .addSnapshotListener { snapshot, _ in
                let list = snapshot?.documents.compactMap { try? $0.data(as: SharedCookbook.self) } ?? []
                onUpdate(list)
            }
    }

    func listenSharedRecipes(cookbookId: String, onUpdate: @escaping ([Recipe]) -> Void) -> ListenerRegistration {
        db.collection("sharedCookbooks").document(cookbookId).collection("recipes")
            .order(by: "updatedAt", descending: true)
            .addSnapshotListener { snapshot, _ in
                let list = snapshot?.documents.compactMap { try? $0.data(as: Recipe.self) } ?? []
                onUpdate(list)
            }
    }

    func createSharedCookbook(name: String, description: String, ownerId: String, ownerName: String, isHostPremium: Bool) async throws -> SharedCookbook {
        let ref = db.collection("sharedCookbooks").document()
        let code = Self.generateInviteCode()
        let cookbook = SharedCookbook(
            docId: ref.documentID,
            name: name,
            description: description,
            ownerId: ownerId,
            hostUserId: ownerId,
            ownerName: ownerName,
            inviteCode: code,
            memberUids: [ownerId],
            memberUserIds: [ownerId],
            memberCount: 1,
            sharingEnabled: true,
            isHostPremium: isHostPremium,
            createdAt: Date(),
            updatedAt: Date()
        )
        try ref.setData(from: cookbook)

        let invite = CookbookInvite(
            docId: code,
            cookbookId: ref.documentID,
            cookbookName: name,
            ownerId: ownerId,
            ownerName: ownerName,
            active: true,
            createdAt: Date(),
            updatedAt: Date()
        )
        try db.collection("cookbookInvites").document(code).setData(from: invite)

        let member = SharedCookbookMember(
            docId: ownerId,
            userId: ownerId,
            displayName: ownerName.isEmpty ? "Host" : ownerName,
            role: "owner",
            joinedAt: Date()
        )
        try ref.collection("members").document(ownerId).setData(from: member)
        return cookbook
    }

    func lookupInvite(code: String) async throws -> CookbookInvite? {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !clean.isEmpty else { return nil }
        let doc = try await db.collection("cookbookInvites").document(clean).getDocument()
        guard doc.exists, let invite = try? doc.data(as: CookbookInvite.self), invite.active else {
            return nil
        }
        return invite
    }

    func joinSharedCookbook(invite: CookbookInvite, userId: String, displayName: String) async throws {
        let ref = db.collection("sharedCookbooks").document(invite.cookbookId)
        try await ref.updateData([
            "memberUserIds": FieldValue.arrayUnion([userId]),
            "memberUids": FieldValue.arrayUnion([userId]),
            "updatedAt": FieldValue.serverTimestamp()
        ])
        let member = SharedCookbookMember(
            docId: userId,
            userId: userId,
            displayName: displayName.isEmpty ? "Family Member" : displayName,
            role: "editor",
            joinedAt: Date()
        )
        try ref.collection("members").document(userId).setData(from: member, merge: true)
    }

    func saveSharedRecipe(_ recipe: Recipe, photos: [PendingPhoto], sharedCookbookId: String, userId: String) async throws -> String {
        let ref = db.collection("sharedCookbooks").document(sharedCookbookId).collection("recipes")
        let docRef = recipe.id.isEmpty ? ref.document() : ref.document(recipe.id)
        var toSave = recipe
        toSave.docId = docRef.documentID
        toSave.sharedCookbookId = sharedCookbookId
        toSave.userId = userId
        toSave.photoCount = photos.count
        toSave.coverThumbnailBase64 = photos.first?.thumbnailBase64 ?? recipe.coverThumbnailBase64
        toSave.photoFilenames = photos.map(\.filename)
        toSave.updatedAt = Date()
        if toSave.createdAt == nil { toSave.createdAt = Date() }
        try docRef.setData(from: toSave, merge: true)
        return docRef.documentID
    }

    func fetchSharedMembers(cookbookId: String) async throws -> [SharedCookbookMember] {
        let snap = try await db.collection("sharedCookbooks").document(cookbookId).collection("members").getDocuments()
        return snap.documents.compactMap { try? $0.data(as: SharedCookbookMember.self) }
    }

    // MARK: - AI Usage & Announcements

    func fetchAiUsage(userId: String) async throws -> UserAiUsage {
        let doc = try await db.collection("users").document(userId).collection("meta").document("aiUsage").getDocument()
        return (try? doc.data(as: UserAiUsage.self)) ?? UserAiUsage(userId: userId)
    }

    func incrementFreeAiScan(userId: String) async throws {
        try await db.collection("users").document(userId).collection("meta").document("aiUsage").setData([
            "userId": userId,
            "freeAiScansUsed": FieldValue.increment(Int64(1)),
            "updatedAt": FieldValue.serverTimestamp()
        ], merge: true)
    }

    func fetchActiveAnnouncements(userId: String) async throws -> [AppNotification] {
        let snap = try await db.collection("appNotifications").whereField("active", isEqualTo: true).getDocuments()
        let all = snap.documents.compactMap { try? $0.data(as: AppNotification.self) }
        return all.filter { $0.isEligibleForUser(userId) }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    private static func generateInviteCode() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in chars.randomElement() })
    }
}
