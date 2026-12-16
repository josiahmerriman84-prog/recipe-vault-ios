import SwiftUI

struct RecipeDetailView: View {
    let recipe: Recipe
    @ObservedObject var viewModel: RecipeVaultViewModel

    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var multiplier: Double = 1.0
    @State private var measurementSystem: MeasurementSystem = .us
    @State private var showCookingMode = false
    @State private var showEditSheet = false
    @State private var showAdaptSheet = false
    @State private var adaptRestrictions: Set<String> = []
    @State private var adaptCustomNote: String = ""
    @State private var isAdapting = false
    @State private var adaptedResult: AdaptedRecipeResult? = nil
    @State private var adaptError: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let img = ImageUtils.decodeBase64Image(recipe.coverThumbnailBase64) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.category.uppercased())
                        .font(theme.typography.metadata(11))
                        .foregroundStyle(theme.primary)

                    Text(recipe.title)
                        .font(theme.typography.display(28))
                        .foregroundStyle(theme.textPrimary)

                    if !recipe.contributor.isEmpty {
                        Text("Shared by \(recipe.contributor)")
                            .font(theme.typography.body(14))
                            .foregroundStyle(theme.textSecondary)
                    }

                    HStack(spacing: 14) {
                        if !recipe.prepTime.isEmpty {
                            Label(recipe.prepTime, systemImage: "clock")
                        }
                        if !recipe.cookTime.isEmpty {
                            Label(recipe.cookTime, systemImage: "flame")
                        }
                        if !recipe.servings.isEmpty {
                            Label(RecipeIngredientScaler.formatServings(recipe.servings, multiplier: multiplier), systemImage: "person.2")
                        }
                    }
                    .font(theme.typography.metadata(12))
                    .foregroundStyle(theme.textSecondary)
                }

                HStack(spacing: 10) {
                    Button {
                        showCookingMode = true
                    } label: {
                        Label("Cooking Mode", systemImage: "mic.fill")
                            .font(theme.typography.body(15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(theme.primary)
                            .foregroundStyle(theme.onPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        showAdaptSheet = true
                    } label: {
                        Label("Alter with AI", systemImage: "sparkles")
                            .font(theme.typography.body(14, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(theme.primaryContainer)
                            .foregroundStyle(theme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }

                scalingBar

                ingredientsCard
                instructionsCard

                if !recipe.familyNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Family Notes")
                            .font(theme.typography.display(18))
                            .foregroundStyle(theme.primary)
                        Text(recipe.familyNotes)
                            .font(theme.typography.body(15))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.hairline, lineWidth: 1))
                }

                if recipe.nutritionEstimate.hasValues {
                    nutritionCard(recipe.nutritionEstimate)
                }
            }
            .padding(16)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    Task { await viewModel.downloadRecipeForOffline(recipe) }
                } label: {
                    Image(systemName: viewModel.downloadedOfflineIds.contains(recipe.id) ? "arrow.down.circle.fill" : "arrow.down.circle")
                }
                Button("Edit") { showEditSheet = true }
                Menu {
                    Button("Delete Recipe", role: .destructive) {
                        Task {
                            await viewModel.deleteRecipe(recipe)
                            dismiss()
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .fullScreenCover(isPresented: $showCookingMode) {
            CookingModeView(
                recipe: recipe,
                multiplier: multiplier,
                measurementSystem: measurementSystem,
                cookIngredientsWithSteps: viewModel.preferencesStore.appearance.cookIngredientsWithSteps
            )
        }
        .sheet(isPresented: $showEditSheet) {
            CaptureAndReviewView(viewModel: viewModel, existingRecipe: recipe)
        }
        .sheet(isPresented: $showAdaptSheet) {
            adaptRecipeSheet
        }
    }

    private var scalingBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(RecipeIngredientScaler.multipliers, id: \.self) { m in
                    let selected = abs(multiplier - m) < 0.01
                    Button {
                        multiplier = m
                    } label: {
                        Text(RecipeIngredientScaler.formatMultiplierLabel(m))
                            .font(theme.typography.metadata(12))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? theme.primary : theme.surface)
                            .foregroundStyle(selected ? theme.onPrimary : theme.textPrimary)
                            .clipShape(Capsule())
                    }
                }
            }
            Spacer()
            Picker("Units", selection: $measurementSystem) {
                ForEach(MeasurementSystem.allCases) { sys in
                    Text(sys.label).tag(sys)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 120)
        }
    }

    private var ingredientsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ingredients")
                .font(theme.typography.display(20))
                .foregroundStyle(theme.textPrimary)

            ForEach(RecipeSectionCodec.decodeSections(recipe.ingredients)) { section in
                if !section.title.isEmpty {
                    Text(section.title)
                        .font(theme.typography.body(15, weight: .semibold))
                        .foregroundStyle(theme.primary)
                        .padding(.top, 4)
                }
                ForEach(section.items, id: \.self) { item in
                    let transformed = RecipeIngredientScaler.transformIngredientLine(
                        item,
                        multiplier: multiplier,
                        targetSystem: measurementSystem
                    )
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .foregroundStyle(theme.primary)
                        Text(transformed)
                            .font(theme.typography.body(15))
                            .foregroundStyle(theme.textPrimary)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.hairline, lineWidth: 1))
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Instructions")
                .font(theme.typography.display(20))
                .foregroundStyle(theme.textPrimary)

            let sections = RecipeSectionCodec.decodeSections(recipe.instructions)
            var counter = 0
            ForEach(sections) { section in
                if !section.title.isEmpty {
                    Text(section.title)
                        .font(theme.typography.body(15, weight: .semibold))
                        .foregroundStyle(theme.primary)
                }
                ForEach(Array(section.items.enumerated()), id: \.offset) { idx, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(idx + 1)")
                            .font(theme.typography.metadata(12))
                            .frame(width: 24, height: 24)
                            .background(theme.primaryContainer)
                            .foregroundStyle(theme.primary)
                            .clipShape(Circle())
                        Text(step)
                            .font(theme.typography.body(15))
                            .foregroundStyle(theme.textPrimary)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.hairline, lineWidth: 1))
    }

    private func nutritionCard(_ n: NutritionEstimate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Estimated Nutrition")
                .font(theme.typography.display(18))
                .foregroundStyle(theme.textPrimary)
            if !n.summary.isEmpty {
                Text(n.summary)
                    .font(theme.typography.body(12))
                    .foregroundStyle(theme.textSecondary)
            }
            HStack(spacing: 14) {
                nutritionPill("Calories", "\(n.calories)")
                nutritionPill("Protein", "\(n.proteinG)g")
                nutritionPill("Carbs", "\(n.carbsG)g")
                nutritionPill("Fat", "\(n.fatG)g")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.hairline, lineWidth: 1))
    }

    private func nutritionPill(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(theme.typography.metadata(14)).foregroundStyle(theme.textPrimary)
            Text(label).font(theme.typography.metadata(10)).foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var adaptRecipeSheet: some View {
        NavigationStack {
            Form {
                Section("Dietary Restrictions") {
                    ForEach(DietaryCatalog.standardTags, id: \.self) { tag in
                        Toggle(tag, isOn: Binding(
                            get: { adaptRestrictions.contains(tag) },
                            set: { on in
                                if on { adaptRestrictions.insert(tag) } else { adaptRestrictions.remove(tag) }
                            }
                        ))
                    }
                }
                Section("Custom Instruction") {
                    TextField("e.g. Make it in an Instant Pot or Air Fryer", text: $adaptCustomNote, axis: .vertical)
                }
                if let adaptedResult {
                    Section("Adapted Preview: \(adaptedResult.title)") {
                        Text(adaptedResult.adaptationNotes)
                        Button("Save as New Copy") {
                            Task {
                                let draft = RecipeDraft(
                                    title: adaptedResult.title,
                                    category: recipe.category,
                                    cookbookName: recipe.effectiveCookbookName,
                                    cookbookNames: recipe.effectiveCookbookNames,
                                    contributor: recipe.contributor,
                                    prepTime: adaptedResult.prepTime,
                                    cookTime: adaptedResult.cookTime,
                                    servings: adaptedResult.servings,
                                    ingredientSections: adaptedResult.ingredientSections,
                                    instructionSections: adaptedResult.instructionSections,
                                    stepIngredients: adaptedResult.stepIngredients,
                                    familyNotes: "\(recipe.familyNotes)\n\nAI Adaptation: \(adaptedResult.adaptationNotes)".trimmingCharacters(in: .whitespacesAndNewlines),
                                    dietaryTags: adaptedResult.dietaryTags,
                                    nutrition: adaptedResult.nutrition
                                )
                                _ = try? await viewModel.saveRecipe(draft: draft, existingId: nil, photos: [])
                                showAdaptSheet = false
                            }
                        }
                    }
                }
                if let adaptError {
                    Section { Text(adaptError).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Alter Recipe with AI")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { showAdaptSheet = false } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isAdapting ? "Adapting..." : "Generate") {
                        Task { await runAdaptation() }
                    }
                    .disabled(isAdapting)
                }
            }
        }
    }

    private func runAdaptation() async {
        guard viewModel.canUseAiFeature() else { return }
        isAdapting = true
        adaptError = nil
        defer { isAdapting = false }
        do {
            adaptedResult = try await viewModel.visionExtractor.adaptRecipe(
                recipe,
                targetRestrictions: Array(adaptRestrictions),
                customInstruction: adaptCustomNote,
                modelPreference: viewModel.preferencesStore.appearance.aiModelPreference
            )
            await viewModel.recordAiUsage()
        } catch {
            adaptError = error.localizedDescription
        }
    }
}
