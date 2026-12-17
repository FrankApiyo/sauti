import Testing
@testable import SautiCore

@Suite struct DictationTextTests {
    @Test(arguments: ["\n", "\n\n", " \n\n "])
    func aRecentRowForOnlyLineBreaksSaysSo(text: String) {
        #expect(DictationText.recentTitle(text) == "(line break)")
    }

    @Test func aRecentRowIsOneLineOfAtMostSixtyCharacters() {
        #expect(DictationText.recentTitle("Hi") == "Hi")
        #expect(DictationText.recentTitle("First line\nsecond line") == "First line second line")
        let long = String(repeating: "a", count: 61)
        #expect(DictationText.recentTitle(long) == String(repeating: "a", count: 60) + "…")
    }

    /// A terminal takes no line breaks, so "new line" alone leaves nothing to type.
    @Test(arguments: ["New line.", "New paragraph."])
    func onlyLineBreaksLeftOutByATerminalAreNamed(raw: String) {
        #expect(DictationText.emptyNotice(raw: raw, corrections: Replacements([])) == DictationText.terminalLineBreakNotice)
    }

    @Test func onlyFillersAreNoWords() {
        #expect(DictationText.emptyNotice(raw: "Um.", corrections: Replacements([])) == DictationText.noWordsNotice)
    }

    @Test func nothingLeftAfterAScratchIsNamed() {
        let raw = "Meet at 3. Scratch that."
        let outcome = TextPipeline.run(raw, corrections: Replacements([]), style: .prose)
        #expect(DictationText.emptyNotice(for: outcome, raw: raw, corrections: Replacements([]))
            == "Scratched: nothing to paste")
    }

    @Test(arguments: [("Um.", DictationText.noWordsNotice), ("New line.", DictationText.terminalLineBreakNotice)])
    func otherEmptyResultsKeepTheirNotice(raw: String, notice: String) {
        let outcome = TextPipeline.run(raw, corrections: Replacements([]), style: .terminal)
        #expect(outcome.text.isEmpty)
        #expect(DictationText.emptyNotice(for: outcome, raw: raw, corrections: Replacements([])) == notice)
    }

    @Test func aScratchNoticeCountsTheSentencesAndHoldsNoText() {
        #expect(DictationText.scratchNotice(removed: 1) == "Scratch that: removed one sentence")
        #expect(DictationText.scratchNotice(removed: 2) == "Scratch that: removed 2 sentences")
    }
}
