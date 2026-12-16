import XCTest
@testable import RecipeVault

final class RecipeModelsTests: XCTestCase {
    func testSectionCodecRoundTrip() {
        let sections = [
            RecipeSection(title: "Crust", items: ["2 cups flour", "1/2 cup butter"]),
            RecipeSection(title: "Filling", items: ["4 apples"])
        ]
        let encoded = RecipeSectionCodec.encodeSections(sections)
        XCTAssertEqual(encoded, ["## Crust", "2 cups flour", "1/2 cup butter", "## Filling", "4 apples"])
        let decoded = RecipeSectionCodec.decodeSections(encoded)
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].title, "Crust")
        XCTAssertEqual(decoded[1].items, ["4 apples"])
    }

    func testCsvExportIncludesBomAndEscaping() {
        let recipe = Recipe(title: "Grandma's Pie, Classic", ingredients: ["1 cup sugar"], instructions: ["Bake at 350F"])
        let csv = CanvaExportGenerator.generateCsv(recipes: [recipe], options: CanvaExportOptions())
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}Title,"))
        XCTAssertTrue(csv.contains("\"Grandma's Pie, Classic\""))
    }
}
