import Foundation

struct IndexedIngredient: Hashable, Identifiable {
    let globalIndex: Int
    let sectionTitle: String
    let text: String
    var id: Int { globalIndex }
}

struct IngredientQueryMatch: Hashable {
    let spokenAnswer: String
    let matchedIndices: [Int]
    let matchedLines: [String]
}

enum CookingIngredientHelper {
    private static let stopWords: Set<String> = [
        "cup", "cups", "tbsp", "tbsps", "tablespoon", "tablespoons",
        "tsp", "tsps", "teaspoon", "teaspoons", "oz", "ounce", "ounces",
        "fl", "fluid", "lb", "lbs", "pound", "pounds", "g", "gram", "grams",
        "kg", "kilogram", "kilograms", "ml", "milliliter", "milliliters",
        "l", "liter", "liters", "stick", "sticks", "clove", "cloves",
        "can", "cans", "jar", "jars", "package", "packages", "pkg", "bag", "bags",
        "pinch", "pinches", "dash", "dashes", "bunch", "bunches", "sprig", "sprigs",
        "slice", "slices", "head", "heads", "piece", "pieces", "quart", "quarts",
        "pint", "pints", "gallon", "gallons", "drop", "drops", "dozen",
        "large", "medium", "small", "fresh", "freshly", "dried", "ground",
        "unsalted", "salted", "extra", "virgin", "whole", "cold", "warm", "hot",
        "room", "temperature", "melted", "softened", "chopped", "finely",
        "roughly", "coarsely", "diced", "minced", "sliced", "grated", "shredded",
        "beaten", "whisked", "sifted", "divided", "optional", "taste", "plus",
        "more", "for", "serving", "topping", "garnish", "all", "purpose",
        "all-purpose", "granulated", "packed", "lightly", "firmly", "raw",
        "cooked", "lean", "boneless", "skinless", "peeled", "cored", "seeded",
        "drained", "rinsed", "toasted", "crushed", "halved", "quartered",
        "and", "or", "of", "the", "a", "an", "with", "without", "in", "into", "to"
    ]

    static func flattenIndexedIngredients(_ sections: [RecipeSection]) -> [IndexedIngredient] {
        var result: [IndexedIngredient] = []
        var idx = 0
        for sec in sections {
            for item in sec.items {
                result.append(IndexedIngredient(globalIndex: idx, sectionTitle: sec.title.trimmingCharacters(in: .whitespacesAndNewlines), text: item))
                idx += 1
            }
        }
        return result
    }

    static func answerIngredientQuery(_ query: String, sections: [RecipeSection]) -> IngredientQueryMatch {
        let indexed = flattenIndexedIngredients(sections)
        guard !indexed.isEmpty else {
            return IngredientQueryMatch(
                spokenAnswer: "This recipe has no ingredients listed.",
                matchedIndices: [],
                matchedLines: []
            )
        }

        let cleanQuery = normalizePhrase(query)
        let queryTokens = tokenizeMeaningful(cleanQuery, removeUnits: true)
        let effectiveTokens = queryTokens.isEmpty ? tokenizeMeaningful(cleanQuery, removeUnits: false) : queryTokens
        guard !effectiveTokens.isEmpty else {
            return IngredientQueryMatch(
                spokenAnswer: "Let me show the ingredients list.",
                matchedIndices: [],
                matchedLines: []
            )
        }

        var scored: [(IndexedIngredient, Int)] = []
        for item in indexed {
            let fullNorm = normalizePhrase(item.text)
            let tokens = tokenizeMeaningful(fullNorm, removeUnits: false)
            var score = 0
            if fullNorm.contains(cleanQuery) { score += 10 }
            for qt in effectiveTokens {
                if tokens.contains(where: { $0 == qt || $0.hasPrefix(qt) || qt.hasPrefix($0) }) {
                    score += 4
                }
            }
            if score > 0 {
                scored.append((item, score))
            }
        }

        scored.sort { $0.1 > $1.1 }
        guard let top = scored.first else {
            return IngredientQueryMatch(
                spokenAnswer: "I didn't find \(query) in the ingredients list.",
                matchedIndices: [],
                matchedLines: []
            )
        }

        let topItems = scored.filter { $0.1 >= top.1 - 2 }.prefix(3).map(\.0)
        let lines = topItems.map(\.text)
        let spoken = lines.count == 1
            ? "You need \(lines[0])."
            : "Here is what you need: \(lines.joined(separator: "; "))."
        return IngredientQueryMatch(
            spokenAnswer: spoken,
            matchedIndices: topItems.map(\.globalIndex),
            matchedLines: lines
        )
    }

    static func ingredientsForStep(
        stepText: String,
        stepIndex: Int,
        encodedStepIngredients: [String],
        sections: [RecipeSection]
    ) -> [String] {
        let precomputed = StepIngredientCodec.forStep(encodedStepIngredients, stepIndex: stepIndex)
        if !precomputed.isEmpty { return precomputed }

        let lowerStep = normalizePhrase(stepText)
        let flat = flattenIndexedIngredients(sections)
        return flat.compactMap { item in
            let coreTokens = tokenizeMeaningful(normalizePhrase(item.text), removeUnits: true)
            guard !coreTokens.isEmpty else { return nil }
            let matched = coreTokens.contains { token in
                token.count >= 3 && lowerStep.contains(token)
            }
            return matched ? item.text : nil
        }
    }

    private static func normalizePhrase(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: #"[^\w\s'-]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func tokenizeMeaningful(_ normalized: String, removeUnits: Bool) -> [String] {
        normalized.split(separator: " ").map(String.init).filter { token in
            guard !token.isEmpty else { return false }
            if removeUnits && stopWords.contains(token) { return false }
            if removeUnits && token.allSatisfy(\.isNumber) { return false }
            return true
        }
    }
}
