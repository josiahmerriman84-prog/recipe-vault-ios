import Foundation

enum BatchJobStatus: String, Codable {
    case queued
    case extracting
    case saving
    case saved
    case readyForReview
    case failed
}

struct BatchImportJob: Identifiable, Hashable {
    var id: String = UUID().uuidString
    var stagedImageURLs: [URL]
    var thumbnailBase64: String
    var filename: String
    var sourceIndex: Int
    var targetCookbooks: [String] = [defaultCookbookName]
    var contributor: String = ""
    var autoSave: Bool = true
    var status: BatchJobStatus = .queued
    var extractedDraft: RecipeDraft? = nil
    var savedRecipeId: String? = nil
    var errorMessage: String? = nil
    var createdAt: Date = Date()

    var photoCount: Int { stagedImageURLs.count }

    var isRunning: Bool {
        status == .extracting || status == .saving
    }

    var isPendingOrRunning: Bool {
        status == .queued || isRunning
    }

    var isCompletedOrFailed: Bool {
        status == .saved || status == .readyForReview || status == .failed
    }

    var displayTitle: String {
        let title = extractedDraft?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? "Recipe Photo #\(sourceIndex)" : title
    }
}

struct BatchImportState: Hashable {
    var jobs: [BatchImportJob] = []
    var targetCookbookName: String = defaultCookbookName
    var defaultContributor: String = ""
    var autoSaveToCookbook: Bool = true
    var isStagingImages: Bool = false
    var stagingTotalCount: Int = 0
    var isSheetVisible: Bool = false

    var hasJobs: Bool { !jobs.isEmpty || isStagingImages }
    var totalCount: Int { jobs.count }
    var queuedCount: Int { jobs.filter { $0.status == .queued }.count }
    var savedCount: Int { jobs.filter { $0.status == .saved }.count }
    var readyForReviewCount: Int { jobs.filter { $0.status == .readyForReview }.count }
    var failedCount: Int { jobs.filter { $0.status == .failed }.count }
    var completedCount: Int { jobs.filter(\.isCompletedOrFailed).count }
    var activeCount: Int { jobs.filter(\.isPendingOrRunning).count }
    var currentProcessingJob: BatchImportJob? { jobs.first(where: \.isRunning) }
    var isRunning: Bool { isStagingImages || jobs.contains(where: \.isPendingOrRunning) }

    var progressFraction: Double {
        guard !jobs.isEmpty else { return 0 }
        return min(1, max(0, Double(completedCount) / Double(jobs.count)))
    }
}
