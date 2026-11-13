import XCTest
@testable import AirScribe

final class CodeDictationFormatterTests: XCTestCase {
    private let formatter = CodeDictationFormatter()

    func testIdentifierOperatorsAndStrings() {
        XCTAssertEqual(formatter.format("const camel case user name equals double quote Sam double quote semicolon"),
                       "const userName = \"Sam\";")
        XCTAssertEqual(formatter.format("snake case retry count plus equals one semicolon"), "retry_count += 1;")
        XCTAssertEqual(formatter.format("pascal case user profile open parenthesis close parenthesis"), "UserProfile()")
    }

    func testLongestOperatorWins() {
        XCTAssertEqual(formatter.format("if open parenthesis count greater than or equal to ten logical and ready strictly equals true close parenthesis"),
                       "if (count >= 10 && ready === true)")
        XCTAssertEqual(formatter.format("result equals user optional chaining name null coalescing double quote unknown double quote semicolon"),
                       "result = user?.name ?? \"unknown\";")
    }

    func testStringContentsAreNeverCommandsOrFillers() {
        XCTAssertEqual(formatter.format("message equals double quote um plus equals new line double quote semicolon"),
                       "message = \"um plus equals new line\";")
        XCTAssertEqual(formatter.format("literal plus equals literal um semicolon"), "plus = um;")
        XCTAssertEqual(formatter.format("camel case um value equals one"), "umValue = 1")
    }

    func testExplicitIndentationAndLineBreaks() {
        XCTAssertEqual(formatter.format("function camel case get value open parenthesis close parenthesis open brace new line indent return one semicolon new line dedent close brace"),
                       "function getValue() {\n    return 1;\n}")
    }

    func testAlreadyWrittenCodeIsPreservedExactly() {
        let source = "const value = fetchUser({name: \"um plus\"});\nconsole.log(value);"
        XCTAssertEqual(formatter.format(source), source)
        XCTAssertEqual(formatter.format("const plus = 5;"), "const plus = 5;")
        XCTAssertEqual(formatter.format("const equals = \"um\";"), "const equals = \"um\";")
        XCTAssertEqual(formatter.format("fetchUser(\n    plus,\n    equals\n)"), "fetchUser(\n    plus,\n    equals\n)")
    }

    func testCodeModeDoesNotApplyProseFormattingOrLearningRules() {
        XCTAssertEqual(BasicTextEnhancer().enhance("return false", mode: .code), "return false")
        XCTAssertEqual(BasicTextEnhancer().enhance("u equals five semicolon", mode: .code), "u = 5;")
        XCTAssertEqual(BasicTextEnhancer().enhance("const literal like equals true semicolon", mode: .code), "const like = true;")
    }

    func testSpellingNumbersAndGenericTypes() {
        XCTAssertEqual(formatter.format("spell capital h capital t capital t capital p end spelling equals fifteen semicolon"), "HTTP = 15;")
        XCTAssertEqual(formatter.format("port equals three thousand semicolon"), "port = 3000;")
        XCTAssertEqual(formatter.format("Array open angle bracket String close angle bracket"), "Array<String>")
    }

    func testRecognitionVariantsAndKnownIdentifierSpelling() {
        XCTAssertEqual(formatter.format("CamelCase fetch item open parenthesis close parenthesis"), "fetchItem()")
        XCTAssertEqual(formatter.format("camel case username equals five", vocabulary: ["userName"]), "userName = 5")
        XCTAssertEqual(formatter.format("snake case userid equals five", vocabulary: ["user_id"]), "user_id = 5")
        XCTAssertEqual(formatter.format("literal CamelCase equals five"), "CamelCase = 5")
        XCTAssertEqual(formatter.format("let CamelCaseItemCount equals five semicolon"), "let itemCount = 5;")
        XCTAssertEqual(formatter.format("Message equals lowercase quote Hello World close quote semicolon"), "message = \"hello world\";")
    }

    func testMixedRecognizedSymbolsAndSpokenCommands() {
        XCTAssertEqual(formatter.format("let camel case item count = five semicolon"), "let itemCount = 5;")
        XCTAssertEqual(formatter.format("snake case retry count += one semicolon"), "retry_count += 1;")
        XCTAssertEqual(formatter.format("camel case fetch user(snake case user id);"), "fetchUser(user_id);")
        XCTAssertEqual(formatter.format("if (count greater than or equal to ten)"), "if (count >= 10)")
        XCTAssertEqual(formatter.format("camel case item count plus plus semicolon"), "itemCount++;")
        XCTAssertEqual(formatter.format("if (count!=ten) new line return false semicolon"), "if (count != 10)\nreturn false;")
        XCTAssertEqual(formatter.format("camel case item count-=five semicolon"), "itemCount -= 5;")
    }

    func testQuoteVariantsAndContentRemainLiteral() {
        XCTAssertEqual(formatter.format("message equals open double quote hello close double quote semicolon"), "message = \"hello\";")
        XCTAssertEqual(formatter.format("message equals open double quote hello double quote semicolon"), "message = \"hello\";")
        XCTAssertEqual(formatter.format("message equals double quotes hello double quotes semicolon"), "message = \"hello\";")
        XCTAssertEqual(formatter.format("message equals lowercase quote Hello World double quote semicolon"), "message = \"hello world\";")
        XCTAssertEqual(formatter.format("message equals double quote CamelCaseItemCount x=y um plus double quote semicolon"),
                       "message = \"CamelCaseItemCount x=y um plus\";")
        XCTAssertEqual(formatter.format("message equals \"CamelCaseItemCount x=y um plus\" semicolon"),
                       "message = \"CamelCaseItemCount x=y um plus\";")
    }

    func testPhoneticSpellingAndDigitsForPreciseIdentifiers() {
        XCTAssertEqual(formatter.format("spell capital alpha papa india underscore victor two end spelling equals five semicolon"), "Api_v2 = 5;")
        XCTAssertEqual(formatter.format("spell capital x-ray zero nine end spelling open parenthesis close parenthesis"), "X09()")
        XCTAssertEqual(formatter.format("spell capital juliet charlie end spelling equals one"), "Jc = 1")
        XCTAssertEqual(formatter.format("message equals double quote alpha zero capital bravo double quote"), "message = \"alpha zero capital bravo\"")
    }
}
