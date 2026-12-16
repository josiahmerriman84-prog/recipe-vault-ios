import XCTest
@testable import RecipeVault

final class RecipeIngredientScalerTests: XCTestCase {
    func testScaleUsFractions() {
        let scaled = RecipeIngredientScaler.transformIngredientLine("1/2 cup sugar", multiplier: 2.0, targetSystem: .us)
        XCTAssertEqual(scaled, "1 cup sugar")
    }

    func testConvertToMetric() {
        let metric = RecipeIngredientScaler.transformIngredientLine("1 cup all-purpose flour", multiplier: 1.0, targetSystem: .metric)
        XCTAssertEqual(metric, "235 ml all-purpose flour")
    }

    func testFormatServings() {
        XCTAssertEqual(RecipeIngredientScaler.formatServings("8 servings", multiplier: 2.0), "16 servings")
    }
}
