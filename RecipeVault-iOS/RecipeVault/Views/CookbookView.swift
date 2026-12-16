import PhotosUI
import SwiftUI

struct CookbookView: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    let onAddRecipe: () -> Void
    let onOpenSettings: () -> Void
    let onOpenUpgrade: () -> Void
    let onOpenExport: (String?) -> Void

    @Environment(\.vaultTheme) private var theme
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showNewCookbookDialog = false
    @State private var newCookbookName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerSection
                announcementsSection
                if viewModel.batchImportState.hasJobs {
                    batchProgressBanner
                }
                cookbookStrip
                categoryAndFilterStrip
                recipeGridSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Cookbooks")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.filterState.searchQuery, prompt: "Search recipes, ingredients, or family notes")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(theme.textPrimary)
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                PhotosPicker(selection: $selectedPhotoItems, maxSelectionCount: 12, matching: .images) {
                    Image(systemName: "photo.stack")
                        .foregroundStyle(theme.primary)
                }
                Button(action: onAddRecipe) {
                    Label("Add Recipe", systemImage: "plus.circle.fill")
                        .foregroundStyle(theme.primary)
                }
            }
        }
        .onChange(of: selectedPhotoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var loaded: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        loaded.append(img)
                    }
                }
                selectedPhotoItems = []
                if !loaded.isEmpty {
                    viewModel.enqueueBatchImages(loaded)
                }
            }
        }
        .alert("New Cookbook", isPresented: $showNewCookbookDialog) {
            TextField("e.g. Sunday Suppers", text: $newCookbookName)
            Button("Create") {
                let name = newCookbookName
                newCookbookName = ""
                Task { await viewModel.addCustomCookbook(name) }
            }
            Button("Cancel", role: .cancel) { newCookbookName = "" }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Family Recipe Vault")
                    .font(theme.typography.display(26))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                if !viewModel.subscriptionManager.isProActive {
                    Button(action: onOpenUpgrade) {
                        Text("Family Plus")
                            .font(theme.typography.metadata(11))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(theme.primaryContainer)
                            .foregroundStyle(theme.primary)
                            .clipShape(Capsule())
                    }
                }
            }
            Text("\(viewModel.deduplicatedAllRecipes.count) preserved heirloom recipes")
                .font(theme.typography.metadata(12))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var announcementsSection: some View {
        ForEach(viewModel.visibleAnnouncements) { notice in
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(theme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.effectiveTitle)
                        .font(theme.typography.body(14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    if !notice.effectiveBody.isEmpty {
                        Text(notice.effectiveBody)
                            .font(theme.typography.body(13))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                Spacer()
                Button {
                    viewModel.dismissedAnnouncementIds.insert(notice.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(12)
            .background(theme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.hairline, lineWidth: 1))
        }
    }

    private var batchProgressBanner: some View {
        Button {
            viewModel.batchImportState.isSheetVisible = true
        } label: {
            HStack(spacing: 12) {
                if viewModel.batchImportState.isRunning {
                    ProgressView()
                        .tint(theme.primary)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Batch Photo Import (\(viewModel.batchImportState.completedCount)/\(viewModel.batchImportState.totalCount))")
                        .font(theme.typography.body(14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text("Tap to inspect queue")
                        .font(theme.typography.body(12))
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(12)
            .background(theme.primaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var cookbookStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(
                    title: "All (\(viewModel.deduplicatedAllRecipes.count))",
                    isSelected: viewModel.filterState.selectedCookbook == nil
                ) {
                    viewModel.filterState.selectedCookbook = nil
                }

                ForEach(viewModel.availableCookbooks, id: \.self) { cb in
                    let count = viewModel.cookbookCounts[cb.lowercased()] ?? 0
                    filterPill(
                        title: "\(cb) (\(count))",
                        isSelected: viewModel.filterState.selectedCookbook?.caseInsensitiveCompare(cb) == .orderedSame
                    ) {
                        viewModel.filterState.selectedCookbook = cb
                    }
                }

                Button {
                    showNewCookbookDialog = true
                } label: {
                    Label("New", systemImage: "plus")
                        .font(theme.typography.metadata(12))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(theme.surface)
                        .foregroundStyle(theme.primary)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var categoryAndFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    viewModel.filterState.offlineOnly.toggle()
                } label: {
                    Label("Offline (\(viewModel.downloadedOfflineIds.count))", systemImage: "arrow.down.circle")
                        .font(theme.typography.metadata(11))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(viewModel.filterState.offlineOnly ? theme.accent : theme.surface)
                        .foregroundStyle(viewModel.filterState.offlineOnly ? theme.onAccent : theme.textSecondary)
                        .clipShape(Capsule())
                }

                ForEach(viewModel.availableCategories, id: \.self) { cat in
                    let selected = viewModel.filterState.selectedCategory?.caseInsensitiveCompare(cat) == .orderedSame
                    Button {
                        viewModel.filterState.selectedCategory = selected ? nil : cat
                    } label: {
                        Text(cat)
                            .font(theme.typography.metadata(11))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? theme.primary : theme.surface)
                            .foregroundStyle(selected ? theme.onPrimary : theme.textSecondary)
                            .clipShape(Capsule())
                    }
                }

                if viewModel.filterState.hasActiveFilters {
                    Button("Clear") { viewModel.clearFilters() }
                        .font(theme.typography.metadata(11))
                        .foregroundStyle(theme.primary)
                }
            }
        }
    }

    @ViewBuilder
    private var recipeGridSection: some View {
        if viewModel.filteredRecipes.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "book.closed")
                    .font(.system(size: 44))
                    .foregroundStyle(theme.textSecondary)
                Text(viewModel.filterState.hasActiveFilters ? "No matching recipes" : "Your vault is ready")
                    .font(theme.typography.display(20))
                    .foregroundStyle(theme.textPrimary)
                Text(viewModel.filterState.hasActiveFilters
                     ? "Try clearing a filter or searching another ingredient."
                     : "Snap an heirloom recipe card or type in a family favorite to begin.")
                    .font(theme.typography.body(14))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button(action: onAddRecipe) {
                    Text("Add First Recipe")
                        .font(theme.typography.body(15, weight: .semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(theme.primary)
                        .foregroundStyle(theme.onPrimary)
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 14)], spacing: 14) {
                ForEach(viewModel.filteredRecipes) { recipe in
                    NavigationLink {
                        RecipeDetailView(recipe: recipe, viewModel: viewModel)
                    } label: {
                        RecipeCardView(
                            recipe: recipe,
                            isOfflineSaved: viewModel.downloadedOfflineIds.contains(recipe.id)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.typography.body(13, weight: isSelected ? .semibold : .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? theme.primary : theme.cardSurface)
                .foregroundStyle(isSelected ? theme.onPrimary : theme.textPrimary)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(isSelected ? theme.primary : theme.hairline, lineWidth: 1)
                )
        }
    }
}

private struct RecipeCardView: View {
    let recipe: Recipe
    let isOfflineSaved: Bool
    @Environment(\.vaultTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let img = ImageUtils.decodeBase64Image(recipe.coverThumbnailBase64) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack {
                Text(recipe.category.uppercased())
                    .font(theme.typography.metadata(10))
                    .foregroundStyle(theme.primary)
                Spacer()
                if isOfflineSaved {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.caption)
                        .foregroundStyle(theme.accent)
                }
            }

            Text(recipe.title)
                .font(theme.typography.display(19))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)

            if !recipe.contributor.isEmpty {
                Text("Shared by \(recipe.contributor)")
                    .font(theme.typography.body(13))
                    .foregroundStyle(theme.textSecondary)
            }

            HStack(spacing: 12) {
                let ingCount = RecipeSectionCodec.countItems(recipe.ingredients)
                let stepCount = RecipeSectionCodec.countItems(recipe.instructions)
                Text("\(ingCount) ingredients")
                    .font(theme.typography.metadata(11))
                    .foregroundStyle(theme.textSecondary)
                Text("•")
                    .foregroundStyle(theme.textSecondary)
                Text("\(stepCount) steps")
                    .font(theme.typography.metadata(11))
                    .foregroundStyle(theme.textSecondary)
            }

            if !recipe.dietaryTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recipe.dietaryTags.prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(theme.typography.metadata(10))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(theme.accentContainer)
                                .foregroundStyle(theme.accent)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(theme.hairline, lineWidth: 1)
        )
    }
}
