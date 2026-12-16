import SwiftUI

struct BatchImportSheet: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Batch Settings") {
                    Picker("Target Cookbook", selection: $viewModel.batchImportState.targetCookbookName) {
                        ForEach(viewModel.availableCookbooks, id: \.self) { cb in
                            Text(cb).tag(cb)
                        }
                    }
                    Toggle("Auto-save extracted recipes", isOn: $viewModel.batchImportState.autoSaveToCookbook)
                }

                Section("Queue (\(viewModel.batchImportState.completedCount)/\(viewModel.batchImportState.totalCount))") {
                    ForEach(viewModel.batchImportState.jobs) { job in
                        HStack(spacing: 12) {
                            if let thumb = ImageUtils.decodeBase64Image(job.thumbnailBase64) {
                                Image(uiImage: thumb)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(job.displayTitle)
                                    .font(theme.typography.body(14, weight: .semibold))
                                Text(statusLabel(job.status))
                                    .font(theme.typography.metadata(11))
                                    .foregroundStyle(statusColor(job.status))
                                if let err = job.errorMessage {
                                    Text(err)
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                            Spacer()
                            if job.isRunning {
                                ProgressView()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Batch Photo Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if viewModel.batchImportState.failedCount > 0 {
                        Button("Retry Failed") {
                            viewModel.retryFailedBatchJobs()
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if viewModel.batchImportState.completedCount > 0 {
                        Button("Clear Done") {
                            viewModel.clearCompletedBatchJobs()
                        }
                    }
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func statusLabel(_ status: BatchJobStatus) -> String {
        switch status {
        case .queued: return "Queued"
        case .extracting: return "Transcribing with Gemini..."
        case .saving: return "Saving to Cookbook..."
        case .saved: return "Saved"
        case .readyForReview: return "Ready for Review"
        case .failed: return "Failed"
        }
    }

    private func statusColor(_ status: BatchJobStatus) -> Color {
        switch status {
        case .saved, .readyForReview: return .green
        case .failed: return .red
        default: return .secondary
        }
    }
}
