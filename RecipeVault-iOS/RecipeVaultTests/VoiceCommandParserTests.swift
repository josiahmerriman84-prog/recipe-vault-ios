import XCTest
@testable import RecipeVault

final class VoiceCommandParserTests: XCTestCase {
    func testStepNavigationCommands() {
        XCTAssertEqual(VoiceCommandParser.parse("next step"), .nextStep)
        XCTAssertEqual(VoiceCommandParser.parse("previous"), .previousStep)
        XCTAssertEqual(VoiceCommandParser.parse("go to step 3"), .goToStep(oneBasedStepNumber: 3))
    }

    func testTimerCommand() {
        XCTAssertEqual(
            VoiceCommandParser.parse("set a 10 minute timer"),
            .setTimer(durationSeconds: 600, label: "10 min")
        )
    }

    func testIngredientQuery() {
        XCTAssertEqual(
            VoiceCommandParser.parse("how much butter do i need"),
            .queryIngredientAmount(ingredientQuery: "butter")
        )
    }
}
