import Testing
@testable import SautiCore

@Suite struct StuttersTests {
    @Test(arguments: [
        ("I I think we should ship it.", "I think we should ship it."),
        ("Send it to the the team today.", "Send it to the team today."),
        ("We we can do that.", "We can do that."),
        ("It's a a good idea.", "It's a good idea."),
        ("They they they said no.", "They said no."),
        ("The the build failed.", "The build failed."),
        ("Sawa. She she will call.", "Sawa. She will call."),
        ("the the the end", "the end"),
        ("And and then she she left.", "And and then she left."),
        ("\"We we can,\" she said.", "\"We can,\" she said."),
        ("(the the list)", "(the list)"),
        ("Done.\nWe we can go.", "Done.\nWe can go."),
    ])
    func removesTheSecondCopyOfADoubledListWord(input: String, expected: String) {
        #expect(Stutters.remove(input).text == expected)
    }

    @Test(arguments: [
        "Tell IT it is down.",
        "Ann said it, it is not true.",
        "I, I think.",
        "I got an A a week ago.",
        "Press A a few times.",
        "Spell it A A R O N.",
        "I love The The.",
        "I love the the.",
        "Who do I talk to to get access?",
        "I want to to go to to the shop.",
        "Log in in five minutes.",
        "Turn it on on Monday.",
        "What it is is a scam.",
        "I told you you were wrong.",
        "I know that that is true.",
        "She had had enough.",
        "Twende pole pole.",
        "Sawa sawa, tutaonana.",
        "Move a a.txt to b",
        "Give it an a a-ok.",
        "the\nthe milk",
        "the\tthe milk",
        "the  the milk",
        "we should, we should go",
        "we should we should go",
        "he he that's funny",
        "THE THE build",
        "visit the The Hague office",
        "the. The end",
        "the-the",
        "I I'm sure",
        "Ask Nikita a question.",
        "Bathe the dog.",
    ])
    func leavesEverythingElse(input: String) {
        #expect(Stutters.remove(input).text == input)
    }

    @Test(arguments: [
        "We finished Phase I I think it works.",
        "World War I I remember well.",
        "Done. Then Phase I I think.",
        "Ask Ann I I think.",
    ])
    func keepsANumeralIAfterACapitalisedWordInsideASentence(input: String) {
        #expect(Stutters.remove(input).text == input)
    }

    @Test(arguments: [
        ("I I think so.", "I think so."),
        ("Done. I I think so.", "Done. I think so."),
        ("Yesterday I I went home.", "Yesterday I went home."),
        ("Done. Then I I left.", "Done. Then I left."),
        ("Hi Ann, I I think so.", "Hi Ann, I think so."),
        ("Ann and I I think so.", "Ann and I think so."),
        ("Done.\nPhase I I think.", "Done.\nPhase I think."),
    ])
    func stillRemovesADoubledIAtOrNearASentenceStart(input: String, expected: String) {
        #expect(Stutters.remove(input).text == expected)
    }

    @Test func countsTheRemovedCopies() {
        #expect(Stutters.remove("They they they said I I would.").removed == 3)
        #expect(Stutters.remove("Nothing doubled here.").removed == 0)
    }
}

@Suite struct StuttersPipelineTests {
    @Test func aDoubleLeftByARemovedFillerGoes() {
        #expect(TextPipeline.process("I um I think so.", corrections: Replacements([]), style: .prose) == "I think so.")
    }

    @Test(arguments: [("I I think", "I I think"), ("we we should", "we we should")])
    func aTerminalKeepsEveryWord(input: String, expected: String) {
        let result = TextPipeline.run(input, corrections: Replacements([]), style: .terminal)
        #expect(result.text == expected)
        #expect(result.doubledWordsRemoved == 0)
    }

    @Test func runsAfterTheCorrections() {
        let corrections = Replacements.parse("the the => The The\nyou you => you")
        #expect(TextPipeline.process("I love the the band", corrections: corrections, style: .prose) == "I love The The band")
        #expect(TextPipeline.process("I love the the", corrections: corrections, style: .prose) == "I love The The")
        #expect(TextPipeline.process("If you you go", corrections: corrections, style: .prose) == "If you go")
    }

    @Test func runsAfterScratchThat() {
        let result = TextPipeline.run("We we met. Scratch that. They they left.", corrections: Replacements([]), style: .prose)
        #expect(result.text == "They left.")
        #expect(result.scratches == 1)
        #expect(result.doubledWordsRemoved == 1)
    }

    @Test func chatStyleRemovesThemToo() {
        let result = TextPipeline.run("I I think so.", corrections: Replacements([]), style: .chat)
        #expect(result.text == "I think so")
        #expect(result.doubledWordsRemoved == 1)
    }
}
