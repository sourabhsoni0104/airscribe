import XCTest
@testable import AirScribe

final class BasicTextEnhancerTests: XCTestCase {
    private let enhancer = BasicTextEnhancer()
    private let correctionLearner = CorrectionLearner()

    func testRemovesFillersAndExpandsYou() {
        let input = "hey um can u help me with like writing an email to my boss about um vacation"
        let output = enhancer.enhance(input, mode: .email)
        // Email mode now supplies the sign-off the speaker did not dictate.
        XCTAssertEqual(
            output,
            "Hey, can you help me with writing an email to my boss about vacation?\n\nRegards,"
        )
    }

    func testKeepsSingleLetterAbbreviationsWhenExpandingYou() {
        XCTAssertEqual(
            enhancer.enhance("I moved to the U.S. last year", mode: .general),
            "I moved to the U.S. last year."
        )
        XCTAssertEqual(
            enhancer.enhance("can u send it", mode: .general),
            "Can you send it?"
        )
    }

    func testARepeatAroundAFillerIsCollapsed() {
        XCTAssertEqual(
            enhancer.enhance("um so can we move the uh the review to Thursday I mean Friday afternoon", mode: .general),
            "So can we move the review to Friday afternoon?"
        )
        XCTAssertEqual(enhancer.enhance("he had uh had enough", mode: .general), "He had had enough.")
    }

    func testHesitationAfterCommonWordsIsRemovedUnlessItIsNamed() {
        XCTAssertEqual(enhancer.enhance("ask the um factory for a uh sample", mode: .general), "Ask the factory for a sample.")
        XCTAssertEqual(enhancer.enhance("she told me the uh price", mode: .general), "She told me the price.")
        XCTAssertEqual(enhancer.enhance("delete the word um from the title", mode: .general), "Delete the word um from the title.")
        XCTAssertEqual(enhancer.enhance("please remove the um", mode: .general), "Please remove the um.")
    }

    func testSpokenAddressesAreJoined() {
        XCTAssertEqual(
            enhancer.enhance("write to hello at symbol example dot com", mode: .general), "Write to hello@example.com."
        )
        XCTAssertEqual(
            enhancer.enhance("write to hello at symbol example dot co dot in", mode: .general), "Write to hello@example.co.in."
        )
        XCTAssertEqual(enhancer.enhance("it is on example dot org now", mode: .general), "It is on example.org now.")
        for unchanged in ["The dot com years were wild", "Put a dot in the middle", "Connect the first dot to the next"] {
            XCTAssertEqual(enhancer.enhance(unchanged, mode: .general), unchanged + ".")
        }
    }

    func testQuestionsAfterALeadInWordGetAQuestionMark() {
        XCTAssertEqual(enhancer.enhance("but could you send it again today", mode: .general), "But could you send it again today?")
        XCTAssertEqual(
            enhancer.enhance("quick question can we meet today", mode: .email, framesEmail: false),
            "Quick question, can we meet today?"
        )
        for statement in ["So do I", "And when it rains we stay inside", "So will the others when they arrive", "But can openers are useful in a kitchen"] {
            XCTAssertEqual(enhancer.enhance(statement, mode: .general), statement + ".")
        }
    }

    func testShortChatQuestionEndsWithQuestionMark() {
        XCTAssertEqual(enhancer.enhance("can you help", mode: .chat), "Can you help?")
        XCTAssertEqual(enhancer.enhance("are we still on", mode: .chat), "Are we still on?")
    }

    func testShortChatStatementEndsWithExclamation() {
        XCTAssertEqual(enhancer.enhance("thanks so much", mode: .chat), "Thanks so much!")
        XCTAssertEqual(enhancer.enhance("see you there", mode: .chat), "See you there!")
    }

    func testLongChatStatementEndsWithPeriod() {
        XCTAssertEqual(
            enhancer.enhance("I will send the finished draft over tomorrow morning", mode: .chat),
            "I will send the finished draft over tomorrow morning."
        )
    }

    func testKeepsLegitimateRepeatedWords() {
        XCTAssertEqual(
            enhancer.enhance("she had had enough of it", mode: .general),
            "She had had enough of it."
        )
        XCTAssertEqual(
            enhancer.enhance("that that file is the wrong one", mode: .general),
            "That that file is the wrong one."
        )
    }

    func testStillCollapsesDictationStutters() {
        XCTAssertEqual(
            enhancer.enhance("the the report is ready", mode: .general),
            "The report is ready."
        )
    }

    func testDropsDeterminerStrandedByARestartedPhrase() {
        XCTAssertEqual(
            enhancer.enhance("the it shouldn't be hardcoded", mode: .general),
            "It shouldn't be hardcoded."
        )
        XCTAssertEqual(
            enhancer.enhance("I think the they are wrong about this", mode: .general),
            "I think they are wrong about this."
        )
        XCTAssertEqual(
            enhancer.enhance("send me a your address", mode: .general),
            "Send me your address."
        )
    }

    func testKeepsDeterminersThatActuallyModifySomething() {
        XCTAssertEqual(
            enhancer.enhance("the item is hardcoded", mode: .general),
            "The item is hardcoded."
        )
        XCTAssertEqual(
            enhancer.enhance("a hardcoded value is bad", mode: .general),
            "A hardcoded value is bad."
        )
        XCTAssertEqual(
            enhancer.enhance("the iteration was slow", mode: .general),
            "The iteration was slow."
        )
    }

    func testStyleShorteningsDoNotApplyOutsideTheirApp() {
        // Shortening "our" to "r" for a forum post is house style, not a fix.
        XCTAssertFalse(BasicTextEnhancer.appliesInEveryApp(heard: "our", correction: "r"))
        XCTAssertFalse(BasicTextEnhancer.appliesInEveryApp(heard: "you", correction: "u"))
        XCTAssertFalse(BasicTextEnhancer.appliesInEveryApp(heard: "gonna", correction: "going to"))
    }

    func testMisheardNamesApplyEverywhere() {
        XCTAssertTrue(BasicTextEnhancer.appliesInEveryApp(heard: "cadence", correction: "Kadenze"))
        XCTAssertTrue(BasicTextEnhancer.appliesInEveryApp(heard: "sourab", correction: "Sourabh"))
    }

    func testDoesNotApplyLearnedCorrectionsKeyedOnCommonWords() {
        // A single edit of an everyday word must not rewrite every later dictation.
        let output = enhancer.enhance(
            "send it to the team",
            mode: .general,
            learnedCorrections: ["to": "too"]
        )
        XCTAssertEqual(output, "Send it to the team.")
    }

    func testDoesNotLearnCorrectionsKeyedOnCommonWords() {
        XCTAssertNil(correctionLearner.learn(from: "send it to Ana", to: "send it too Ana"))
        XCTAssertNil(correctionLearner.learn(from: "there is the file", to: "their is the file"))
    }

    func testStillLearnsDistinctiveCorrections() {
        let learning = correctionLearner.learn(
            from: "ask Sarah about the cadence",
            to: "ask Sarah about the Kadenze"
        )
        XCTAssertEqual(learning?.replacements["cadence"], "Kadenze")
    }

    func testDoesNotRemoveMeaningfulLike() {
        let output = enhancer.enhance("I like local software", mode: .general)
        XCTAssertEqual(output, "I like local software.")
    }

    func testPreservesMeaningfulDiscourseAndComparisons() {
        for input in [
            "I would rather stay home",
            "I am sorry about the delay",
            "Like the previous version, this works offline",
            "Let's say we deploy on Friday",
            "You know the answer",
            "Work with like minded people",
            "This is what I mean by accuracy"
        ] {
            XCTAssertEqual(enhancer.enhance(input, mode: .general), input + ".", input)
        }
    }

    func testPreservesValidWordsThatResembleHomophoneErrors() {
        for input in [
            "Raise your right hand",
            "Thank you for your welcome message",
            "We sent it to many people",
            "We look forward to more releases",
            "The ones I bought are blue",
            "The once popular app is gone",
            "I think it's way too expensive",
            "Keep its very first version"
        ] {
            XCTAssertEqual(enhancer.enhance(input, mode: .general), input + ".", input)
        }
    }

    func testVocabularyAndCorrectionsAreLiteralReplacementText() {
        XCTAssertEqual(
            enhancer.enhance("Use price token", mode: .general, learnedCorrections: ["price token": "$1"]),
            "Use $1."
        )
        XCTAssertEqual(
            enhancer.enhance("Use dollar$1 now", mode: .general, vocabulary: ["Dollar$1"]),
            "Use Dollar$1 now."
        )
    }

    func testTalkingAboutSymbolsDoesNotInsertThem() {
        for input in [
            "A question mark means this is a question",
            "Print the words question mark",
            "The at symbol separates the user and domain",
            "An exclamation mark is too strong",
            "The word um should stay here"
        ] {
            XCTAssertEqual(enhancer.enhance(input, mode: .general), input + ".")
        }
        XCTAssertEqual(enhancer.enhance("Are you coming question mark", mode: .general), "Are you coming?")
        XCTAssertEqual(enhancer.enhance("Write literal question mark here", mode: .general), "Write question mark here.")
        XCTAssertEqual(enhancer.enhance("Keep `um plus question mark` unchanged", mode: .general), "Keep `um plus question mark` unchanged.")
    }

    func testRemovesFumblesAndKeepsTheExplicitCorrection() {
        XCTAssertEqual(
            enhancer.enhance("the command is port, I mean put", mode: .general),
            "The command is put."
        )
        XCTAssertEqual(
            enhancer.enhance("I I need the final version", mode: .general),
            "I need the final version."
        )
        XCTAssertEqual(
            enhancer.enhance("use port but I meant put for the command", mode: .general),
            "Use put for the command."
        )
    }

    func testSpokenFullStopUsesGrammaticalContext() {
        XCTAssertEqual(
            enhancer.enhance("send it now full stop start the next item", mode: .general),
            "Send it now. Start the next item."
        )
        XCTAssertEqual(
            enhancer.enhance("send it now full stop then we can leave", mode: .general),
            "Send it now. Then we can leave."
        )
        XCTAssertEqual(
            enhancer.enhance("print the words full stop", mode: .general),
            "Print the words full stop."
        )
        XCTAssertEqual(
            enhancer.enhance("a full stop is different from a comma", mode: .general),
            "A full stop is different from a comma."
        )
        XCTAssertEqual(
            enhancer.enhance("I said full stop but it inserted a symbol", mode: .general),
            "I said full stop but it inserted a symbol."
        )
        XCTAssertEqual(
            enhancer.enhance("I want the word full stop to be printed", mode: .general),
            "I want the word full stop to be printed."
        )
        XCTAssertEqual(
            enhancer.enhance("full stop can also be written as a period", mode: .general),
            "Full stop can also be written as a period."
        )
        XCTAssertEqual(
            enhancer.enhance("what is full stop", mode: .general),
            "What is full stop?"
        )
        XCTAssertEqual(
            enhancer.enhance("full stop", mode: .general),
            "Full stop."
        )
        XCTAssertEqual(
            enhancer.enhance("send it now full stop", mode: .general),
            "Send it now."
        )
    }

    func testPreservesVocabularyCapitalization() {
        let output = enhancer.enhance("airscribe works offline", mode: .general, vocabulary: ["AirScribe"])
        XCTAssertEqual(output, "AirScribe works offline.")
    }

    func testNearbyContextRepairsSplitCompoundTerms() {
        let output = enhancer.enhance(
            "use the coral lip stick shade",
            mode: .general,
            vocabulary: ["lipstick"]
        )
        XCTAssertEqual(output, "Use the coral lipstick shade.")
    }

    func testResolvesOnesAndOnceFromContext() {
        XCTAssertEqual(
            enhancer.enhance("use the once on the left", mode: .general),
            "Use the ones on the left."
        )
        XCTAssertEqual(
            enhancer.enhance("for ones send it early", mode: .general),
            "For once send it early."
        )
        XCTAssertEqual(
            enhancer.enhance("ones a week is enough", mode: .general),
            "Once a week is enough."
        )
    }

    func testResolvesSimilarHomophonesOnlyInClearGrammar() {
        XCTAssertEqual(enhancer.enhance("your right about that", mode: .general), "You're right about that.")
        XCTAssertEqual(enhancer.enhance("their is another option", mode: .general), "There is another option.")
        XCTAssertEqual(enhancer.enhance("it is to late", mode: .general), "It is too late.")
        XCTAssertEqual(enhancer.enhance("we should of waited", mode: .general), "We should have waited.")
    }

    func testLearnsSingleWordCorrectionAndVocabulary() {
        let result = correctionLearner.learn(
            from: "Please ask Jon about deployment.",
            to: "Please ask John about deployment."
        )
        XCTAssertEqual(
            result,
            CorrectionLearningResult(replacements: ["jon": "John"], vocabulary: ["John"])
        )
        XCTAssertEqual(
            enhancer.enhance(
                "please ask jon tomorrow",
                mode: .general,
                learnedCorrections: result?.replacements ?? [:]
            ),
            "Please ask John tomorrow."
        )
    }

    func testLearnsOneWordToTwoWordCorrection() {
        let result = correctionLearner.learn(
            from: "Open the textbook.",
            to: "Open the text box."
        )

        XCTAssertEqual(result?.replacements["textbook"], "text box")
        XCTAssertEqual(result?.vocabulary, [])
        XCTAssertEqual(
            enhancer.enhance(
                "select the textbook",
                mode: .general,
                learnedCorrections: result?.replacements ?? [:]
            ),
            "Select the text box."
        )
    }

    func testLearnsTwoWordsAsOneWord() {
        let result = correctionLearner.learn(
            from: "Choose the coral lip stick shade.",
            to: "Choose the coral lipstick shade."
        )

        XCTAssertEqual(result?.replacements["lip stick"], "lipstick")
        XCTAssertEqual(
            enhancer.enhance(
                "use the lip stick color",
                mode: .general,
                learnedCorrections: result?.replacements ?? [:]
            ),
            "Use the lipstick color."
        )
    }

    func testLearnedPhraseMatchesFlexibleWhitespace() {
        XCTAssertEqual(
            enhancer.enhance(
                "open the text   book now",
                mode: .general,
                learnedCorrections: ["text book": "text box"]
            ),
            "Open the text box now."
        )
    }

    func testDoesNotLearnContinuedTypingOrPunctuationOnlyEdits() {
        XCTAssertNil(
            correctionLearner.learn(
                from: "Send the report.",
                to: "Send the report tomorrow."
            )
        )
        XCTAssertNil(
            correctionLearner.learn(
                from: "Send the report.",
                to: "Send the report!"
            )
        )
    }

    func testIgnoresCasingOnlyCorrectionsForCommonWords() {
        XCTAssertNil(
            correctionLearner.learn(
                from: "please send the note",
                to: "Please send the note"
            )
        )

        XCTAssertEqual(
            enhancer.enhance(
                "we saw the note",
                mode: .general,
                learnedCorrections: ["the": "The"]
            ),
            "We saw the note."
        )
    }

    func testLearnsNewTermButRejectsUnrelatedRewrite() {
        XCTAssertEqual(
            correctionLearner.learn(
                from: "Deploy the service today.",
                to: "Deploy the Kubernetes service today."
            )?.vocabulary,
            ["Kubernetes"]
        )
        XCTAssertNil(
            correctionLearner.learn(
                from: "Send the note.",
                to: "This is completely unrelated content with many different words."
            )
        )
    }

    func testAddsQuotationMarksAroundDirectSpeech() {
        XCTAssertEqual(
            enhancer.enhance("I said do you see any…", mode: .general),
            "I said, “Do you see any…”"
        )
        XCTAssertEqual(
            enhancer.enhance("I asked where are the files?", mode: .general),
            "I asked, “Where are the files?”"
        )
    }

    func testDoesNotQuoteIndirectSpeech() {
        XCTAssertEqual(
            enhancer.enhance("I said that we should leave", mode: .general),
            "I said that we should leave."
        )
    }

    func testConvertsSpokenSymbolNames() {
        XCTAssertEqual(
            enhancer.enhance(
                "email me at sourabh at the rate symbol example dot symbol com",
                mode: .general
            ),
            "Email me at sourabh@example.com."
        )
        XCTAssertEqual(
            enhancer.enhance("use hash symbol AirScribe", mode: .general),
            "Use #AirScribe."
        )
    }

    func testEmailModeWrapsACasualMessageInformally() {
        XCTAssertEqual(
            enhancer.enhance("quick question, can we meet today", mode: .email),
            "Hi,\n\nQuick question, can we meet today?\n\nRegards,"
        )
    }

    func testEmailModeWrapsAFormalMessageFormally() {
        XCTAssertEqual(
            enhancer.enhance(
                "kindly review the attached proposal at your earliest convenience",
                mode: .email
            ),
            "Dear Sir/Madam,\n\nKindly review the attached proposal at your earliest convenience.\n\nThanking you,\n\nYours sincerely,"
        )
    }

    func testEmailModeAddsNothingTheSpeakerAlreadyDictated() {
        XCTAssertEqual(
            enhancer.enhance("Hi Alex, can we meet today? Thanks,", mode: .email),
            "Hi Alex, can we meet today? Thanks,"
        )
    }

    func testEmailModeSuppliesOnlyTheMissingHalf() {
        // A greeting was dictated, so only the sign-off is added.
        XCTAssertEqual(
            enhancer.enhance("Hi Alex, can we meet today", mode: .email),
            "Hi Alex, can we meet today?\n\nRegards,"
        )
    }

    func testEmailModeNeverInventsARecipientName() {
        let output = enhancer.enhance("please send the invoice", mode: .email)
        XCTAssertTrue(output.hasPrefix("Hi,\n\n") || output.hasPrefix("Dear Sir/Madam,\n\n"))
        XCTAssertFalse(output.contains("[") , "No placeholder recipient may appear")
    }

    func testEmailFramingCanBeTurnedOff() {
        XCTAssertEqual(
            enhancer.enhance("can we meet today", mode: .email, framesEmail: false),
            "Can we meet today?"
        )
    }

    func testOtherModesAreNeverFramed() {
        XCTAssertEqual(
            enhancer.enhance("kindly review the attached proposal", mode: .general),
            "Kindly review the attached proposal."
        )
        XCTAssertEqual(enhancer.enhance("can we meet today", mode: .chat), "Can we meet today?")
    }

    func testFullEnhancerPreservesParagraphBreaks() {
        XCTAssertEqual(
            enhancer.enhance("first paragraph.\n\nsecond paragraph.", mode: .general),
            "First paragraph.\n\nsecond paragraph."
        )
    }
}

final class PauseAwarePunctuationTests: XCTestCase {
    func testTransfersSemanticPunctuationFromTimingGuide() {
        let result = PauseAwarePunctuation.apply(
            to: "hello everyone how are you today I am doing well",
            using: "Hello, everyone. How are you today? I am doing well.",
            timings: []
        )
        XCTAssertEqual(result, "Hello, everyone. How are you today? I am doing well.")
    }

    func testLongPauseCreatesSentenceBoundary() {
        let words = ["I", "finished", "the", "draft", "please", "review", "it"]
        let timings = words.enumerated().map { index, word in
            let start = index < 4 ? Double(index) * 0.25 : 2.4 + Double(index - 4) * 0.25
            return TranscribedWordTiming(text: word, startTime: start, endTime: start + 0.18)
        }
        let result = PauseAwarePunctuation.apply(
            to: "i finished the draft please review it",
            using: "I finished the draft please review it",
            timings: timings
        )
        XCTAssertEqual(result, "I finished the draft. Please review it")
    }

    func testShortPauseDoesNotSplitIncompletePhrase() {
        let timings = [
            TranscribedWordTiming(text: "send", startTime: 0, endTime: 0.2),
            TranscribedWordTiming(text: "the", startTime: 0.25, endTime: 0.45),
            TranscribedWordTiming(text: "message", startTime: 1.1, endTime: 1.35)
        ]
        let result = PauseAwarePunctuation.apply(
            to: "send the message",
            using: "Send the message",
            timings: timings
        )
        XCTAssertEqual(result, "Send the message")
    }

    func testAbruptStopUsesEllipsisForHangingQuestion() {
        let timings = [
            TranscribedWordTiming(text: "do", startTime: 0, endTime: 0.18),
            TranscribedWordTiming(text: "you", startTime: 0.22, endTime: 0.38),
            TranscribedWordTiming(text: "see", startTime: 0.42, endTime: 0.6),
            TranscribedWordTiming(text: "any", startTime: 0.64, endTime: 0.82)
        ]
        let result = PauseAwarePunctuation.apply(
            to: "do you see any",
            using: "Do you see any?",
            timings: timings,
            audioDuration: 0.94
        )
        XCTAssertEqual(result, "Do you see any…")
    }

    func testPreservesParagraphsQuotesAndParentheses() {
        let result = PauseAwarePunctuation.apply(
            to: "he said “hello world”\n\n(then we left)",
            using: "He said, “hello world.”\n\n(Then we left.)",
            timings: []
        )
        XCTAssertEqual(result, "He said, “hello world.”\n\n(Then we left.)")
    }

    func testPreservesExistingExpressivePunctuation() {
        let result = PauseAwarePunctuation.apply(
            to: "wait—what?! Really?",
            using: "wait what really",
            timings: []
        )
        XCTAssertEqual(result, "Wait—what?! Really?")
    }

    func testDoesNotCapitalizeAfterAbbreviations() {
        let result = PauseAwarePunctuation.apply(
            to: "we support e.g. examples and Dr. smith",
            using: "We support e.g. examples and Dr. smith",
            timings: []
        )
        XCTAssertEqual(result, "We support e.g. examples and Dr. smith")
    }

    func testLongPauseInfersQuestionBoundary() {
        let words = ["can", "you", "help", "me", "I", "found", "it"]
        let timings = words.enumerated().map { index, word in
            let start = index < 4 ? Double(index) * 0.22 : 1.85 + Double(index - 4) * 0.22
            return TranscribedWordTiming(text: word, startTime: start, endTime: start + 0.16)
        }
        let result = PauseAwarePunctuation.apply(
            to: "can you help me I found it",
            using: "can you help me I found it",
            timings: timings
        )
        XCTAssertEqual(result, "Can you help me? I found it")
    }

    func testPauseInsideSubordinateClauseUsesCommaInsteadOfPeriod() {
        let words = ["whenever", "I", "stop", "it", "adds", "punctuation"]
        let timings = words.enumerated().map { index, word in
            let start = index < 3 ? Double(index) * 0.22 : 1.75 + Double(index - 3) * 0.22
            return TranscribedWordTiming(text: word, startTime: start, endTime: start + 0.16)
        }
        let result = PauseAwarePunctuation.apply(
            to: "whenever I stop. it adds punctuation",
            using: "Whenever I stop. It adds punctuation.",
            timings: timings
        )
        XCTAssertEqual(result, "Whenever I stop, it adds punctuation.")
    }

    func testModeratePauseDoesNotBlindlyCopySystemPeriod() {
        let timings = [
            TranscribedWordTiming(text: "we", startTime: 0, endTime: 0.15),
            TranscribedWordTiming(text: "reviewed", startTime: 0.2, endTime: 0.4),
            TranscribedWordTiming(text: "the", startTime: 0.45, endTime: 0.58),
            TranscribedWordTiming(text: "proposal", startTime: 0.63, endTime: 0.84),
            TranscribedWordTiming(text: "especially", startTime: 1.44, endTime: 1.7),
            TranscribedWordTiming(text: "pricing", startTime: 1.75, endTime: 1.96),
        ]
        let result = PauseAwarePunctuation.apply(
            to: "we reviewed the proposal. especially pricing",
            using: "We reviewed the proposal. Especially pricing.",
            timings: timings
        )
        XCTAssertEqual(result, "We reviewed the proposal, especially pricing.")
    }
}

final class SpeechContextPhrasesTests: XCTestCase {
    func testContextIsSplitIntoUsableVocabularyPhrases() {
        let phrases = SpeechContextPhrases.extract(
            from: """
            Active app: Notes
            Window: Product launch
            Preferred vocabulary: AirScribe, Kubernetes
            Focused text: Pick the coral lipstick shade for Priyanka.
            """
        )

        XCTAssertTrue(phrases.contains("AirScribe"))
        XCTAssertTrue(phrases.contains("Kubernetes"))
        XCTAssertTrue(phrases.contains("lipstick"))
        XCTAssertTrue(phrases.contains("Priyanka"))
        XCTAssertFalse(phrases.contains { $0.contains("\n") })
    }
}
