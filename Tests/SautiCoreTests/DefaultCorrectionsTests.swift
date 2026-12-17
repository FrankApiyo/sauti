import Testing
@testable import SautiCore

@Suite struct DefaultCorrectionsTests {
    private let corrections = Replacements.parse(DefaultLists.corrections)
    private var lines: [String] { DefaultLists.corrections.split(separator: "\n").map(String.init) }

    @Test(arguments: [
        "Post the results to the team hub.",
        "Git pull, then push to the hub.",
        "Every sub has an agent.",
    ])
    func ordinaryEnglishIsLeftAlone(sentence: String) {
        #expect(corrections.apply(sentence) == sentence)
    }

    @Test func theSpokenFormsOfTheExamplesAreCorrected() {
        #expect(corrections.apply("open git hub now") == "open GitHub now")
        #expect(corrections.apply("a post gres table and a postgres QL view") == "a PostgreSQL table and a PostgreSQL view")
    }

    @Test func theHeaderSaysWhereMatchingReachesInsideWords() {
        let header = "# Matching ignores case. A spoken form also matches next to an apostrophe, hyphen or dot."
        #expect(lines.contains(header))
        #expect(!DefaultLists.corrections.contains("only replaces whole words"))
    }

    /// The header line above, checked against the matcher.
    @Test(arguments: [
        ("a SUB AGENT here", "a subagent here"),
        ("the sub agent's job", "the subagent's job"),
        ("pre-sub agent", "pre-subagent"),
        ("sub agent.md", "subagent.md"),
    ])
    func matchingIgnoresCaseAndReachesNextToAnApostropheHyphenOrDot(spoken: String, written: String) {
        #expect(corrections.apply(spoken) == written)
    }

    @Test(arguments: [
        ("Sub agents are great. Sub agent too.", "Subagents are great. Subagent too."),
        ("Sub agent is down.", "Subagent is down."),
        ("Really? Sub agents! Sub agent.", "Really? Subagents! Subagent."),
        ("Done\nSub agent next", "Done\nSubagent next"),
        ("Done.  Sub agent next", "Done.  Subagent next"),
        ("\"Sub agent is down,\" he said.", "\"Subagent is down,\" he said."),
        ("(Sub agent is down.)", "(Subagent is down.)"),
        ("Done. \u{201C}Sub agents\u{201D} work.", "Done. \u{201C}Subagents\u{201D} work."),
        ("- Sub agent is down.", "- Subagent is down."),
        ("Done\n* Sub agent next", "Done\n* Subagent next"),
        ("\u{2022} Sub agent", "\u{2022} Subagent"),
        ("- \"Sub agent\"", "- \"Subagent\""),
    ])
    func aLowercaseWrittenFormTakesTheCapitalOfASentenceStart(spoken: String, written: String) {
        #expect(corrections.apply(spoken) == written)
    }

    @Test(arguments: [
        ("Open Sub Agents now", "Open subagents now"),
        ("sub agents are great", "subagents are great"),
        ("Use a tool, e.g. Sub agents.", "Use a tool, e.g. subagents."),
        ("Wait... Sub agent is back.", "Wait... subagent is back."),
        ("He said \"Sub agent is down\"", "He said \"subagent is down\""),
        ("Pick a - Sub agent", "Pick a - subagent"),
        ("-Sub agent", "-subagent"),
    ])
    func aLowercaseWrittenFormStaysLowercaseElsewhere(spoken: String, written: String) {
        #expect(corrections.apply(spoken) == written)
    }

    @Test func aMixedCaseWrittenFormIsWrittenAsItIsAtASentenceStart() {
        #expect(Replacements.parse("i phone => iPhone").apply("I phone sales. I phone too.") == "iPhone sales. iPhone too.")
    }

    @Test func aCorrectionAtASentenceStartIsCapitalisedLikeTheWordAfterAFiller() {
        let viaCorrection = TextPipeline.process("Sub agent is down.", corrections: corrections, style: .prose)
        let afterFiller = TextPipeline.process("Uh, subagent is down.", corrections: corrections, style: .prose)
        #expect(viaCorrection == "Subagent is down.")
        #expect(afterFiller == viaCorrection)
    }

    @Test func theHeaderSaysTheLastLineForASpokenFormWins() {
        #expect(lines.contains("# A later line for the same spoken form replaces an earlier one."))
    }

    @Test func theHeaderExampleIsOneOfTheDefaultRules() {
        let examples = lines.filter { $0.hasPrefix("#   ") }.map { String($0.dropFirst(4)) }
        #expect(!examples.isEmpty)
        #expect(examples.allSatisfy(lines.contains))
    }
}
