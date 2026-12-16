import PhotosUI
import SwiftUI

struct CaptureAndReviewView: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    let existingRecipe: Recipe?

    @Environment(\.vaultTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var draft: RecipeDraft
    @State private var photos: [PendingPhoto] = []
    @State private var selectedPickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var isExtracting = false
    @State private var isSaving = false
    @State private var errorMessage: String? = nil

    init(viewModel: RecipeVaultViewModel, existingRecipe: Recipe? = nil) {
        self.viewModel = viewModel
        self.existingRecipe = existingRecipe
        if let r = existingRecipe {
            _draft = State(initialValue: RecipeDraft(
                title: r.title,
                category: r.category,
                cookbookName: r.effectiveCookbookName,
                cookbookNames: r.effectiveCookbookNames,
                contributor: r.contributor,
                prepTime: r.prepTime,
                cookTime: r.cookTime,
                servings: r.servings,
                ingredientSections: RecipeSectionCodec.decodeSections(r.ingredients, ensureNonEmptyEditor: true),
                instructionSections: RecipeSectionCodec.decodeSections(r.instructions, ensureNonEmptyEditor: true),
                stepIngredients: r.stepIngredients,
                familyNotes: r.familyNotes,
                dietaryTags: r.dietaryTags,
                nutrition: r.nutritionEstimate
            ))
        } else {
            _draft = State(initialValue: RecipeDraft())
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                photoCaptureSection
                metadataSection
                ingredientsEditorSection
                instructionsEditorSection
                notesAndTagsSection
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(existingRecipe == nil ? "Add Recipe" : "Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isSaving ? "Saving..." : "Save to Vault") {
                        Task { await save() }
                    }
                    .disabled(isSaving || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraImagePicker { image in
                    appendImage(image)
                }
            }
            .onChange(of: selectedPickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            appendImage(img)
                        }
                    }
                    selectedPickerItems = []
                }
            }
        }
    }

    private var photoCaptureSection: some View {
        Section("Recipe Card Photos") {
            HStack(spacing: 12) {
                Button {
                    showCamera = true
                } label: {
                    Label("Take Photo", systemImage: "camera.fill")
                }
                .buttonStyle(.bordered)
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                PhotosPicker(selection: $selectedPickerItems, maxSelectionCount: 6, matching: .images) {
                    Label("Choose Photos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.bordered)
            }

            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(photos) { photo in
                            if let uiImg = UIImage(data: photo.previewData) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                Button {
                    Task { await transcribePhotosWithAI() }
                } label: {
                    if isExtracting {
                        HStack {
                            ProgressView()
                            Text("Transcribing with Gemini...")
                        }
                    } else {
                        Label("Transcribe Recipe with AI", systemImage: "sparkles")
                    }
                }
                .disabled(isExtracting)
            }
        }
    }

    private var metadataSection: some View {
        Section("Recipe Details") {
            TextField("Recipe Title", text: $draft.title)
            Picker("Category", selection: $draft.category) {
                ForEach(viewModel.availableCategories, id: \.self) { cat in
                    Text(cat).tag(cat)
                }
            }
            Picker("Cookbook", selection: $draft.cookbookName) {
                ForEach(viewModel.availableCookbooks, id: \.self) { cb in
                    Text(cb).tag(cb)
                }
            }
            .onChange(of: draft.cookbookName) { _, newVal in
                draft.cookbookNames = [newVal]
            }
            TextField("Shared by (e.g. Grandma Clara)", text: $draft.contributor)
            TextField("Prep Time (e.g. 20 mins)", text: $draft.prepTime)
            TextField("Cook Time (e.g. 45 mins)", text: $draft.cookTime)
            TextField("Servings (e.g. 8 servings)", text: $draft.servings)
        }
    }

    private var ingredientsEditorSection: some View {
        Section("Ingredients") {
            ForEach($draft.ingredientSections) { $section in
                TextField("Section Title (optional, e.g. Pie Crust)", text: $section.title)
                    .font(.subheadline.bold())
                ForEach(section.items.indices, id: \.self) { idx in
                    TextField("Ingredient \(idx + 1)", text: $section.items[idx])
                }
                Button("Add Ingredient") {
                    section.items.append("")
                }
            }
            Button("Add Ingredient Section") {
                draft.ingredientSections.append(RecipeSection())
            }
        }
    }

    private var instructionsEditorSection: some View {
        Section("Instructions") {
            ForEach($draft.instructionSections) { $section in
                TextField("Phase Title (optional, e.g. Filling)", text: $section.title)
                    .font(.subheadline.bold())
                ForEach(section.items.indices, id: \.self) { idx in
                    TextField("Step \(idx + 1)", text: $section.items[idx], axis: .vertical)
                        .lineLimit(2...6)
                }
                Button("Add Step") {
                    section.items.append("")
                }
            }
            Button("Add Instruction Section") {
                draft.instructionSections.append(RecipeSection())
            }
        }
    }

    private var notesAndTagsSection: some View {
        Section("Family Notes & Dietary") {
            TextField("Handwritten memories, tips, or traditions...", text: $draft.familyNotes, axis: .vertical)
                .lineLimit(3...8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(DietaryCatalog.standardTags, id: \.self) { tag in
                        let selected = draft.dietaryTags.contains(tag)
                        Button {
                            if selected {
                                draft.dietaryTags.removeAll { $0 == tag }
                            } else {
                                draft.dietaryTags.append(tag)
                            }
                        } label: {
                            Text(tag)
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? theme.accent : theme.surface)
                                .foregroundStyle(selected ? theme.onAccent : theme.textPrimary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func appendImage(_ image: UIImage) {
        guard let compressed = ImageUtils.compressToBase64(image) else { return }
        let thumb = ImageUtils.thumbnailBase64(image)
        photos.append(PendingPhoto(
            localId: UUID().uuidString,
            filename: "card_\(photos.count + 1).jpg",
            label: photos.isEmpty ? "Front" : "Page \(photos.count + 1)",
            imageBase64: compressed.base64,
            thumbnailBase64: thumb,
            previewData: compressed.data
        ))
    }

    private func transcribePhotosWithAI() async {
        guard viewModel.canUseAiFeature() else { return }
        isExtracting = true
        errorMessage = nil
        defer { isExtracting = false }
        let uiImages = photos.compactMap { UIImage(data: $0.previewData) }
        do {
            let extracted = try await viewModel.visionExtractor.extractRecipe(
                from: uiImages,
                availableCategories: viewModel.availableCategories,
                targetCookbooks: [draft.cookbookName],
                modelPreference: viewModel.preferencesStore.appearance.aiModelPreference
            )
            draft = extracted
            await viewModel.recordAiUsage()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            _ = try await viewModel.saveRecipe(
                draft: draft,
                existingId: existingRecipe?.id,
                photos: photos,
                sharedCookbookId: existingRecipe?.sharedCookbookId ?? ""
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct CameraImagePicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraImagePicker
        init(_ parent: CameraImagePicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImagePicked(img)
            }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
