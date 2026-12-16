import FirebaseAI
import Foundation
import UIKit

final class RecipeVisionExtractor {
    private struct ExtractedSectionJSON: Codable {
        var sectionName: String?
        var items: [String]?
        var steps: [String]?
    }

    private struct StepIngredientsJSON: Codable {
        var stepNumber: Int?
        var ingredients: [String]?
    }

    private struct ExtractedRecipeJSON: Codable {
        var title: String?
        var category: String?
        var contributor: String?
        var prepTime: String?
        var cookTime: String?
        var servings: String?
        var ingredientSections: [ExtractedSectionJSON]?
        var instructionSections: [ExtractedSectionJSON]?
        var familyNotes: String?
        var dietaryTags: [String]?
        var cookModeStepIngredients: [StepIngredientsJSON]?
        var nutritionCalories: Int?
        var nutritionProteinG: Int?
        var nutritionCarbsG: Int?
        var nutritionFatG: Int?
        var nutritionFiberG: Int?
        var nutritionSodiumMg: Int?
        var nutritionSummary: String?
    }

    private struct NutritionOnlyJSON: Codable {
        var dietaryTags: [String]?
        var nutritionCalories: Int?
        var nutritionProteinG: Int?
        var nutritionCarbsG: Int?
        var nutritionFatG: Int?
        var nutritionFiberG: Int?
        var nutritionSodiumMg: Int?
        var nutritionSummary: String?
    }

    private struct AdaptedRecipeJSON: Codable {
        var title: String?
        var prepTime: String?
        var cookTime: String?
        var servings: String?
        var ingredientSections: [ExtractedSectionJSON]?
        var instructionSections: [ExtractedSectionJSON]?
        var dietaryTags: [String]?
        var adaptationNotes: String?
        var cookModeStepIngredients: [StepIngredientsJSON]?
        var nutritionCalories: Int?
        var nutritionProteinG: Int?
        var nutritionCarbsG: Int?
        var nutritionFatG: Int?
        var nutritionFiberG: Int?
        var nutritionSodiumMg: Int?
        var nutritionSummary: String?
    }

    private func makeModel(modelPreference: AiModelPreference, temperature: Float = 0.2) -> GenerativeModel {
        let modelName = modelPreference.modelId ?? "gemini-2.5-flash"
        let config = GenerationConfig(
            temperature: temperature,
            responseMIMEType: "application/json"
        )
        return FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(
            modelName: modelName,
            generationConfig: config
        )
    }

    func extractRecipe(
        from images: [UIImage],
        availableCategories: [String],
        targetCookbooks: [String] = [defaultCookbookName],
        modelPreference: AiModelPreference = .auto
    ) async throws -> RecipeDraft {
        guard !images.isEmpty else {
            throw NSError(domain: "RecipeVisionExtractor", code: 1, userInfo: [NSLocalizedDescriptionKey: "No recipe photos provided."])
        }

        let prompt = """
        You are digitizing heirloom family recipe cards into a structured cookbook.
        Examine all attached photos carefully (they may be front & back of the same card or multi-page).
        Return ONLY valid JSON with these keys:
        - title (string)
        - category (choose best from: \(availableCategories.joined(separator: ", ")))
        - contributor (string, empty if none)
        - prepTime (string), cookTime (string), servings (string)
        - ingredientSections: array of { "sectionName": string, "items": [string] }
        - instructionSections: array of { "sectionName": string, "steps": [string] }
        - familyNotes (string)
        - dietaryTags: array from [\(DietaryCatalog.standardTags.joined(separator: ", "))]
        - cookModeStepIngredients: array of { "stepNumber": int, "ingredients": [string] }
        - nutritionCalories, nutritionProteinG, nutritionCarbsG, nutritionFatG, nutritionFiberG, nutritionSodiumMg (int), nutritionSummary (string)
        """

        var parts: [any PartsRepresentable] = [prompt]
        for img in images {
            let resized = ImageUtils.resizeImage(img, maxDimension: 1024)
            parts.append(resized)
        }

        let model = makeModel(modelPreference: modelPreference, temperature: 0.2)
        let response = try await model.generateContent(parts)
        let rawText = response.text ?? "{}"
        let cleaned = stripMarkdownFences(rawText)
        guard let data = cleaned.data(using: .utf8) else {
            throw NSError(domain: "RecipeVisionExtractor", code: 2, userInfo: [NSLocalizedDescriptionKey: "Empty AI response."])
        }

        let parsed = try JSONDecoder().decode(ExtractedRecipeJSON.self, from: data)
        let ingSections = (parsed.ingredientSections ?? []).map {
            RecipeSection(title: $0.sectionName ?? "", items: ($0.items ?? []).isEmpty ? [""] : ($0.items ?? []))
        }
        let instSections = (parsed.instructionSections ?? []).map {
            RecipeSection(title: $0.sectionName ?? "", items: ($0.steps ?? []).isEmpty ? [""] : ($0.steps ?? []))
        }

        var stepMap: [Int: [String]] = [:]
        for entry in parsed.cookModeStepIngredients ?? [] {
            if let num = entry.stepNumber, num > 0, let items = entry.ingredients {
                stepMap[num - 1] = items
            }
        }

        return RecipeDraft(
            title: parsed.title ?? "Untitled Recipe",
            category: RecipeCategory.normalizeCategoryName(parsed.category, availableCategories: availableCategories),
            cookbookName: targetCookbooks.first ?? defaultCookbookName,
            cookbookNames: normalizeCookbookNames(targetCookbooks),
            contributor: parsed.contributor ?? "",
            prepTime: parsed.prepTime ?? "",
            cookTime: parsed.cookTime ?? "",
            servings: parsed.servings ?? "",
            ingredientSections: ingSections.isEmpty ? [RecipeSection()] : ingSections,
            instructionSections: instSections.isEmpty ? [RecipeSection()] : instSections,
            stepIngredients: StepIngredientCodec.encodeByStep(stepMap),
            familyNotes: parsed.familyNotes ?? "",
            dietaryTags: DietaryCatalog.normalizeTags(parsed.dietaryTags ?? []),
            nutrition: NutritionEstimate(
                calories: max(0, parsed.nutritionCalories ?? 0),
                proteinG: max(0, parsed.nutritionProteinG ?? 0),
                carbsG: max(0, parsed.nutritionCarbsG ?? 0),
                fatG: max(0, parsed.nutritionFatG ?? 0),
                fiberG: max(0, parsed.nutritionFiberG ?? 0),
                sodiumMg: max(0, parsed.nutritionSodiumMg ?? 0),
                summary: parsed.nutritionSummary ?? ""
            )
        )
    }

    func estimateNutritionAndDietary(
        title: String,
        servings: String,
        ingredients: [String],
        modelPreference: AiModelPreference = .auto
    ) async throws -> (nutrition: NutritionEstimate, dietaryTags: [String]) {
        let prompt = """
        Estimate per-serving nutrition and applicable dietary tags for this recipe.
        Title: \(title)
        Servings: \(servings)
        Ingredients: \(ingredients.joined(separator: "; "))
        Return JSON with: dietaryTags ([string]), nutritionCalories, nutritionProteinG, nutritionCarbsG, nutritionFatG, nutritionFiberG, nutritionSodiumMg (int), nutritionSummary (string).
        """
        let model = makeModel(modelPreference: modelPreference, temperature: 0.1)
        let response = try await model.generateContent(prompt)
        let cleaned = stripMarkdownFences(response.text ?? "{}")
        let parsed = try JSONDecoder().decode(NutritionOnlyJSON.self, from: Data(cleaned.utf8))
        let nutrition = NutritionEstimate(
            calories: max(0, parsed.nutritionCalories ?? 0),
            proteinG: max(0, parsed.nutritionProteinG ?? 0),
            carbsG: max(0, parsed.nutritionCarbsG ?? 0),
            fatG: max(0, parsed.nutritionFatG ?? 0),
            fiberG: max(0, parsed.nutritionFiberG ?? 0),
            sodiumMg: max(0, parsed.nutritionSodiumMg ?? 0),
            summary: parsed.nutritionSummary ?? ""
        )
        return (nutrition, DietaryCatalog.normalizeTags(parsed.dietaryTags ?? []))
    }

    func adaptRecipe(
        _ recipe: Recipe,
        targetRestrictions: [String],
        customInstruction: String,
        modelPreference: AiModelPreference = .auto
    ) async throws -> AdaptedRecipeResult {
        let prompt = """
        Adapt the following recipe to satisfy: \(targetRestrictions.joined(separator: ", ")).
        Additional request: \(customInstruction)
        Original Title: \(recipe.title)
        Servings: \(recipe.servings)
        Ingredients: \(recipe.ingredients.joined(separator: "\n"))
        Instructions: \(recipe.instructions.joined(separator: "\n"))
        Return JSON with: title, prepTime, cookTime, servings, ingredientSections [{sectionName, items}], instructionSections [{sectionName, steps}], dietaryTags, adaptationNotes, cookModeStepIngredients [{stepNumber, ingredients}], nutritionCalories, nutritionProteinG, nutritionCarbsG, nutritionFatG, nutritionFiberG, nutritionSodiumMg, nutritionSummary.
        """
        let model = makeModel(modelPreference: modelPreference, temperature: 0.25)
        let response = try await model.generateContent(prompt)
        let cleaned = stripMarkdownFences(response.text ?? "{}")
        let parsed = try JSONDecoder().decode(AdaptedRecipeJSON.self, from: Data(cleaned.utf8))

        let ingSections = (parsed.ingredientSections ?? []).map {
            RecipeSection(title: $0.sectionName ?? "", items: $0.items ?? [])
        }
        let instSections = (parsed.instructionSections ?? []).map {
            RecipeSection(title: $0.sectionName ?? "", items: $0.steps ?? [])
        }
        var stepMap: [Int: [String]] = [:]
        for entry in parsed.cookModeStepIngredients ?? [] {
            if let num = entry.stepNumber, num > 0, let items = entry.ingredients {
                stepMap[num - 1] = items
            }
        }

        return AdaptedRecipeResult(
            title: parsed.title ?? "\(recipe.title) (Adapted)",
            servings: parsed.servings ?? recipe.servings,
            targetRestrictions: targetRestrictions,
            ingredientSections: ingSections,
            instructionSections: instSections,
            dietaryTags: DietaryCatalog.normalizeTags(parsed.dietaryTags ?? []),
            nutrition: NutritionEstimate(
                calories: max(0, parsed.nutritionCalories ?? 0),
                proteinG: max(0, parsed.nutritionProteinG ?? 0),
                carbsG: max(0, parsed.nutritionCarbsG ?? 0),
                fatG: max(0, parsed.nutritionFatG ?? 0),
                fiberG: max(0, parsed.nutritionFiberG ?? 0),
                sodiumMg: max(0, parsed.nutritionSodiumMg ?? 0),
                summary: parsed.nutritionSummary ?? ""
            ),
            adaptationNotes: parsed.adaptationNotes ?? "",
            prepTime: parsed.prepTime ?? recipe.prepTime,
            cookTime: parsed.cookTime ?? recipe.cookTime,
            stepIngredients: StepIngredientCodec.encodeByStep(stepMap)
        )
    }

    private func stripMarkdownFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```json") {
            text = String(text.dropFirst(7))
        } else if text.hasPrefix("```") {
            text = String(text.dropFirst(3))
        }
        if text.hasSuffix("```") {
            text = String(text.dropLast(3))
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
