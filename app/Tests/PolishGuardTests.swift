import XCTest
@testable import AirScribe

final class PolishGuardTests: XCTestCase {
    private let dictation = """
        So I wanted to walk through the migration plan for the billing service before Thursday, \
        because the rollout depends on the new schema landing first and the team needs time to \
        review it. There are 3 open questions about retries that we should settle in the meeting.
        """

    func testAcceptsTightenedPolish() {
        let polished = """
            I wanted to walk through the billing service migration plan before Thursday: the \
            rollout depends on the new schema landing first, and the team needs review time. \
            There are 3 open questions about retries to settle in the meeting.
            """
        XCTAssertTrue(PolishGuard.isPlausible(polished, polishOf: dictation))
    }

    func testRejectsTruncatedPolish() {
        // What a token-limited generation looks like: the tail is simply missing.
        let truncated = "I wanted to walk through the migration plan for the billing"
        XCTAssertFalse(PolishGuard.isPlausible(truncated, polishOf: dictation))
    }

    func testRejectsPolishThatDropsNumbers() {
        let withoutNumber = """
            I wanted to walk through the billing service migration plan before Thursday, since \
            the rollout depends on the new schema and the team needs time to review it. There \
            are several open questions about retries that we should settle in the meeting soon.
            """
        XCTAssertFalse(PolishGuard.isPlausible(withoutNumber, polishOf: dictation))
    }

    func testRejectsEmptyPolish() {
        XCTAssertFalse(PolishGuard.isPlausible("   ", polishOf: dictation))
    }

    func testRejectsChangedOrInventedNumbers() {
        for (original, changed) in [
            ("Send 5 copies", "Send 15 copies"),
            ("Use 1.5 seconds", "Use 5.1 seconds"),
            ("Set it to -5", "Set it to 5"),
            ("Use 5%", "Use 5"),
            ("Send 5 today and 5 tomorrow", "Send 5 today and some tomorrow"),
            ("Send the report", "Send the report by 5")
        ] {
            XCTAssertFalse(PolishGuard.isPlausible(changed, polishOf: original), original)
        }
    }

    func testPreservesDistinctiveTechnicalTerms() {
        XCTAssertFalse(PolishGuard.isPlausible("Open another app", polishOf: "Open AirScribe"))
        XCTAssertFalse(PolishGuard.isPlausible("Set user name", polishOf: "Set user_name"))
        XCTAssertTrue(PolishGuard.isPlausible("Please open AirScribe.", polishOf: "Open AirScribe"))
    }

    func testGeneralModeUsesEnabledIntelligence() {
        let policy = DictationPolishPolicy(mode: .general, onDeviceAvailable: true,
            cloudEnabled: false, waitForPolish: true, isAssistantInvocation: false)
        XCTAssertTrue(policy.shouldPolish)
        XCTAssertTrue(policy.waitBeforeInsertion)
    }

    func testCodePolishPreservesLiteralStringValues() {
        XCTAssertFalse(PolishGuard.isPlausible("const x = \"+\";", polishOf: "const x = \"um plus\";", mode: .code))
        XCTAssertFalse(PolishGuard.isPlausible("```js\nreturn true;\n```", polishOf: "return true;", mode: .code))
        XCTAssertTrue(PolishGuard.isPlausible("const x = \"um plus\";", polishOf: "const x=\"um plus\";", mode: .code))
    }

    func testCleanupPromptRetainsOriginalSpeechForIntent() {
        let prompt = DictationCleanupPrompt.input(draft: "use main staging branch", original: "use main branch no wait staging branch")
        XCTAssertTrue(prompt.contains("use main branch no wait staging branch"))
        XCTAssertTrue(prompt.contains("use main staging branch"))
        let policy = DictationPolishPolicy(mode: .code, onDeviceAvailable: true,
            cloudEnabled: false, waitForPolish: false, isAssistantInvocation: false)
        XCTAssertTrue(policy.waitBeforeInsertion)
    }

    func testCodePolishCannotChangeProgramMeaning() {
        for (original, candidate) in [
            ("return count == 5;", "return count != 5;"),
            ("return false;", "return true;"),
            ("return ready;", "ready;"),
            ("a = 5; b = 7;", "a = 7; b = 5;"),
            ("const x = fetch();", "const x = await fetch();"),
            ("count++;", "count--;"),
            ("const x = 5; // keep +", "const x = 5; // keep -")
        ] {
            XCTAssertFalse(PolishGuard.isPlausible(candidate, polishOf: original, mode: .code), candidate)
        }
        XCTAssertTrue(PolishGuard.isPlausible("if(ready){return count>=5;}",
            polishOf: "if ( ready ) { return count >= 5 ; }", mode: .code))
        XCTAssertTrue(PolishGuard.isPlausible("let trueValue = 5;",
            polishOf: "let trueValue=5;", mode: .code))
    }

    func testPolishPolicyRespectsDisabledProvidersAndAssistant() {
        for mode in WritingMode.allCases {
            let disabled = DictationPolishPolicy(mode: mode, onDeviceAvailable: false,
                cloudEnabled: false, waitForPolish: true, isAssistantInvocation: false)
            XCTAssertFalse(disabled.shouldPolish)
            XCTAssertFalse(disabled.waitBeforeInsertion)
            let assistant = DictationPolishPolicy(mode: mode, onDeviceAvailable: true,
                cloudEnabled: true, waitForPolish: false, isAssistantInvocation: true)
            XCTAssertFalse(assistant.shouldPolish)
            XCTAssertTrue(assistant.waitBeforeInsertion)
        }
    }

    func testRejectsRunawayPolish() {
        let padded = String(repeating: "The speaker discussed the migration at length. ", count: 40)
        XCTAssertFalse(PolishGuard.isPlausible(padded, polishOf: dictation))
    }

    func testAcceptsAnyPolishOfEmptyInput() {
        XCTAssertTrue(PolishGuard.isPlausible("Something", polishOf: ""))
    }

    func testTranslationMustKeepVerbatimTermsAndNumbers() {
        let original = "मैं AirScribe में 25 शब्द बोलता हूँ"
        XCTAssertTrue(
            PolishGuard.isPlausibleTranslation("I speak 25 words in AirScribe", of: original)
        )
        XCTAssertFalse(
            PolishGuard.isPlausibleTranslation("I speak twenty five words in the app", of: original)
        )
    }
}
