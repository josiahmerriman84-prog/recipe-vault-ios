import Foundation

struct CanvaExportOptions: Hashable {
    var includeFamilyNotes: Bool = true
    var includePhotoFilenames: Bool = true
    var batchIndex: Int = 0
    var cookbookTitle: String? = nil
}

enum CanvaExportGenerator {
    static let canvaBulkCreateMaxRows = 300

    static func formatNutritionCompact(_ recipe: Recipe) -> String {
        let n = recipe.nutritionEstimate
        guard n.hasValues else { return "" }
        var parts: [String] = []
        if n.calories > 0 { parts.append("\(n.calories) kcal") }
        if n.proteinG > 0 { parts.append("\(n.proteinG)g protein") }
        if n.carbsG > 0 { parts.append("\(n.carbsG)g carbs") }
        if n.fatG > 0 { parts.append("\(n.fatG)g fat") }
        if n.fiberG > 0 { parts.append("\(n.fiberG)g fiber") }
        if n.sodiumMg > 0 { parts.append("\(n.sodiumMg)mg sodium") }
        return parts.joined(separator: " | ")
    }

    static func generateCsv(recipes: [Recipe], options: CanvaExportOptions) -> String {
        let start = min(options.batchIndex * canvaBulkCreateMaxRows, recipes.count)
        let end = min(start + canvaBulkCreateMaxRows, recipes.count)
        let batchRecipes = Array(recipes[start..<end])

        var lines: [String] = []
        let header = "Title,Category,Contributor,Prep_Cook_Servings,Ingredients,Instructions,Family_Notes,Photo_Filename,Cookbook,Dietary_Tags,Nutrition_Per_Serving"
        lines.append("\u{FEFF}\(header)")

        for recipe in batchRecipes {
            var metaParts: [String] = []
            if !recipe.prepTime.isEmpty { metaParts.append("Prep: \(recipe.prepTime)") }
            if !recipe.cookTime.isEmpty { metaParts.append("Cook: \(recipe.cookTime)") }
            if !recipe.servings.isEmpty { metaParts.append("Serves: \(recipe.servings)") }
            let meta = metaParts.joined(separator: " | ")

            let ingSections = RecipeSectionCodec.decodeSections(recipe.ingredients)
            let ingBlock = ingSections.map { section -> String in
                var block: [String] = []
                if !section.title.isEmpty { block.append("[\(section.title)]") }
                block.append(contentsOf: section.items.filter { !$0.isEmpty }.map { "• \($0)" })
                return block.joined(separator: "\n")
            }.joined(separator: "\n\n")

            let instSections = RecipeSectionCodec.decodeSections(recipe.instructions)
            var stepNumber = 1
            let instBlock = instSections.map { section -> String in
                var block: [String] = []
                if !section.title.isEmpty { block.append("[\(section.title)]") }
                for step in section.items where !step.isEmpty {
                    block.append("\(stepNumber). \(step)")
                    stepNumber += 1
                }
                return block.joined(separator: "\n")
            }.joined(separator: "\n\n")

            let notes = options.includeFamilyNotes ? recipe.familyNotes : ""
            let photoFilename = options.includePhotoFilenames ? (recipe.photoFilenames.first ?? "") : ""
            let cookbookLabel = recipe.effectiveCookbookName
            let dietaryLabel = recipe.dietaryTags.joined(separator: ", ")
            let nutritionLabel = formatNutritionCompact(recipe)

            let row = [
                recipe.title,
                recipe.category,
                recipe.contributor,
                meta,
                ingBlock,
                instBlock,
                notes,
                photoFilename,
                cookbookLabel,
                dietaryLabel,
                nutritionLabel
            ].map(escapeCsvField).joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }

    static func generateMarkdown(recipes: [Recipe], options: CanvaExportOptions) -> String {
        var out: [String] = []
        let heading = options.cookbookTitle?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "Family Recipe Vault"
        out.append("# \(heading)")
        out.append("")
        out.append("> Exported \(recipes.count) heirloom recipe\(recipes.count == 1 ? "" : "s") formatted for Canva Docs & cookbook layouts.")
        out.append("")

        let grouped = Dictionary(grouping: recipes) { $0.category }
        for category in grouped.keys.sorted() {
            out.append("## \(category)")
            out.append("")
            for recipe in grouped[category] ?? [] {
                out.append("### \(recipe.title)")
                if !recipe.contributor.isEmpty {
                    out.append("*Shared by \(recipe.contributor)*")
                }
                out.append("")
                out.append("#### Ingredients")
                for section in RecipeSectionCodec.decodeSections(recipe.ingredients) {
                    if !section.title.isEmpty { out.append("**\(section.title)**") }
                    for item in section.items where !item.isEmpty {
                        out.append("- \(item)")
                    }
                }
                out.append("")
                out.append("#### Instructions")
                var stepNum = 1
                for section in RecipeSectionCodec.decodeSections(recipe.instructions) {
                    if !section.title.isEmpty { out.append("**\(section.title)**") }
                    for step in section.items where !step.isEmpty {
                        out.append("\(stepNum). \(step)")
                        stepNum += 1
                    }
                }
                if options.includeFamilyNotes && !recipe.familyNotes.isEmpty {
                    out.append("")
                    out.append("> **Family Notes:** \(recipe.familyNotes)")
                }
                out.append("")
            }
        }
        return out.joined(separator: "\n")
    }

    static func escapeCsvField(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r")
        if !needsQuotes { return value }
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
