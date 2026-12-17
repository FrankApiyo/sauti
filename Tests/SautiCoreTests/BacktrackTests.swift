import Testing
@testable import SautiCore

private func prose(_ raw: String) -> String {
    TextPipeline.process(raw, corrections: Replacements([]), style: .prose)
}

private func outcome(_ raw: String, style: AppStyle = .prose) -> TextPipeline.Outcome {
    TextPipeline.run(raw, corrections: Replacements([]), style: style)
}

@Suite struct BacktrackTests {
    @Test(arguments: [
        ("Send it Tuesday. Scratch that. Send it Wednesday.", "Send it Wednesday."),
        ("Hi Ann. Send it Tuesday. Scratch that, send it Wednesday.", "Hi Ann. Send it Wednesday."),
        ("Pay $1,500. Scratch that. Pay $900.", "Pay $900."),
        ("Call Dr. Lee. Scratch that. Call Ann.", "Call Ann."),
        ("There is no wait time. Scratch that. There is a short wait.", "There is a short wait."),
        ("Right... turn left. Scratch that. Turn right.", "Turn right."),
        ("Meet at 3. Scratch that. Meet at 4.", "Meet at 4."),
        ("Send the deck to Ann. No, scratch that. Send it to Bob.", "Send it to Bob."),
        ("Done. No scratch that. Go.", "Go."),
        ("Done. Scratch that, it's not done.", "It's not done."),
        ("Ann is late. Bob is not. Scratch that, scratch that.", "Ann is late."),
        ("Drop the needle. Scratch that. Then fade out.", "Then fade out."),
        ("Done! Scratch that! Go.", "Go."),
        ("Wait\u{2026} Scratch that. Go.", "Go."),
        ("Is it done? Scratch that. Go.", "Go."),
        ("Scratch that. Meet at 4. Scratch that.", "Scratch that."),
        ("Done. Scratch that", ""),
    ])
    func removesTheSentenceBeforeACommandSaidAsASentence(input: String, expected: String) {
        #expect(Backtrack.apply(input).text == expected)
    }

    @Test(arguments: [
        "Meet at 3 p.m. on Friday. Scratch that.",
        "Call Ann at 3 p.m. tomorrow. Scratch that.",
        "Ship it to Acme Inc. by Monday. Scratch that.",
        "Ship it to Acme Corp. by Monday. Scratch that.",
        "Bring fruit, e.g. Apples. Scratch that.",
        "Ask Dr. Lee to call. Scratch that.",
        "Send it now. SCRATCH THAT.",
    ])
    func aStopThatIsNotASentenceEndDoesNotEndTheScope(input: String) {
        #expect(Backtrack.apply(input).text == "")
    }

    @Test(arguments: ["Mr", "Mrs", "Ms", "Dr", "Prof", "Hon", "Gov", "Sen", "Rev", "Fr", "Capt", "Col", "Lt", "Sgt", "Maj", "Mt"])
    func aTitleIsNotASentenceEnd(title: String) {
        #expect(Backtrack.apply("Call \(title). Lee now. Scratch that.").text == "")
        #expect(Backtrack.apply("Call Ann. Lee now. Scratch that.").text == "Call Ann.")
    }

    @Test(arguments: [
        "Etc", "St", "Rep", "Gen", "Est", "Approx", "Vs", "Dept", "Univ", "Inc", "Ltd", "Co", "Corp", "Jr", "Sr", "Ave",
        "Rd", "Blvd",
    ])
    func anAbbreviationThatMayEndASentenceLeavesTheCommandAsWords(form: String) {
        let input = "Hi Ann. Call \(form). Lee now. Scratch that. Go."
        let result = Backtrack.apply(input)
        #expect(result.text == input)
        #expect(result.applied == 0)
        #expect(result.leftAsWords == 0)
        #expect(Backtrack.apply("Hi Ann. Call \(form). Scratch that.").text == "Hi Ann. Call \(form). Scratch that.")
        #expect(Backtrack.apply("Hi Ann. Call \(form). by noon. Scratch that.").text == "Hi Ann.")
        #expect(Backtrack.apply("Call \(form). Hi Ann. Lee now. Scratch that.").text == "Call \(form). Hi Ann.")
    }

    @Test(arguments: [
        ("I met Prof. Smith today. Scratch that. I met Ann.", "I met Ann."),
        ("Call Hon. Kimani now. Scratch that.", ""),
        ("See Fig. 3 for details. Scratch that. See Fig. 4.", "See Fig. 4."),
        ("Hi Ann. Read Vol. 2 tonight. Scratch that.", "Hi Ann."),
        ("One. Two. Scratch that. Three.", "One. Three."),
    ])
    func aTitleInsideTheSentenceIsRemovedWithIt(input: String, expected: String) {
        #expect(Backtrack.apply(input).text == expected)
    }

    @Test(arguments: [
        "Bring pens, etc. Then go. Scratch that. Go now.",
        "Call Gen. Smith now. Scratch that. Call Ann.",
        "Ask Gen. Ochieng. Scratch that.",
        "Approx. Ten people came. Scratch that.",
        "We met at Ave. Kenyatta. Scratch that.",
        "I said no. 3 people came. Scratch that.",
        "Bring pens, etc. Then go. Scratch that. Scratch that. Go now.",
        "Hi Ann. Go to Baker St. Then call. Scratch that.",
        "Hi Ann. Talk to the rev. Then go. Scratch that.",
        "Hi Ann. Bring the fig. 3 people came. Scratch that.",
    ])
    func anAbbreviationThatMayEndASentenceInTheScopeLeavesTheWords(input: String) {
        #expect(Backtrack.apply(input).text == input)
        #expect(outcome(input).scratchNearMiss == false)
    }

    @Test(arguments: ["Fig", "Vol", "Ch", "P", "Pp", "Para"])
    func aReferenceFormIsNotASentenceEndBeforeANumber(form: String) {
        #expect(Backtrack.apply("Hi Ann. See \(form). 4 now. Scratch that.").text == "Hi Ann.")
        #expect(Backtrack.apply("Hi Ann. See \(form). Lee now. Scratch that.").text == "Hi Ann. See \(form).")
    }

    @Test(arguments: ["No", "Art", "Sec"])
    func aWordThatMayEndASentenceBeforeANumberLeavesTheWords(form: String) {
        let input = "Hi Ann. See \(form). 4 now. Scratch that."
        #expect(Backtrack.apply(input).text == input)
        #expect(Backtrack.apply("Hi Ann. See \(form). Lee now. Scratch that.").text == "Hi Ann. See \(form).")
    }

    @Test(arguments: [
        ("I said no. Scratch that.", ""),
        ("Bring the art. Scratch that. Bring the vase.", "Bring the vase."),
        ("Turn to the next page. Scratch that.", ""),
    ])
    func aReferenceFormStillEndsASentenceBeforeTheCommand(input: String, expected: String) {
        #expect(Backtrack.apply(input).text == expected)
    }

    @Test(arguments: [
        ("Meet on the 1st. Call Ann. Scratch that.", "Meet on the 1st."),
        ("Ann left. \"Stop,\" she said. Scratch that.", "Ann left."),
        ("Call at 9. 10 people came. Scratch that.", "Call at 9."),
    ])
    func theScopeStopsAtASentenceEndBeforeANumberAQuoteOrAfterAnOrdinal(input: String, expected: String) {
        #expect(Backtrack.apply(input).text == expected)
    }

    @Test(arguments: [
        "Scratch that, we're going with plan B.",
        "Scratch that.",
        "Scratch that",
        "No, scratch that.",
        "Scratch that. Meet at 4.",
        "We had to scratch that idea.",
        "Can you scratch that off the list?",
        "I'll scratch that off the list.",
        "If it looks wrong, scratch that. Then rerun it.",
        "The cat has fleas. Scratch that itch for her.",
        "Can you scratch that itch?",
        "She wrote \"scratch that.\" Then she left.",
        "No wait, I'll do it. Never mind, I found it. I mean it.",
        "Send it Tuesday, scratch that, Wednesday.",
        "Meet at 3, scratch that, meet at 4.",
        "Is it done? Scratch that?",
        "Pay $1,500, no wait, $900.",
        "There was no wait at the clinic. I mean it.",
        "Done.Scratch that.",
        "Done. Scratch that.Go on.",
        "Done. Scratch that... go on.",
        "Done. Scratch that; go on.",
        "Call Dr. Scratch that.",
        "Call Prof. Scratch that.",
        "Go at 3 p.m. Scratch that. Go at 4 p.m.",
        "send it tuesday. scratch that. send it wednesday.",
    ])
    func leavesTheWordsWhenTheCommandIsNotASentenceAfterAnother(input: String) {
        #expect(Backtrack.apply(input).text == input)
    }

    @Test func aRunOfCommandsAtTheDictationStartStaysAsWords() {
        let result = Backtrack.apply("Scratch that. Scratch that. Meet at 4.")
        #expect(result.text == "Scratch that. Scratch that. Meet at 4.")
        #expect(result.applied == 0)
        #expect(result.leftAsWords == 1)
    }

    @Test func commandsInARowCountOnceAndSeparateOnesEachRemoveASentence() {
        let inARow = Backtrack.apply("One. Two. Scratch that. Scratch that. Three.")
        #expect(inARow.text == "One. Three.")
        #expect(inARow.applied == 1)
        let apart = Backtrack.apply("A. Scratch that. B. Scratch that.")
        #expect(apart.text == "")
        #expect(apart.applied == 2)
    }

    @Test func theWordAfterKeepsItsCaseWhenCapitalsAreOff() {
        #expect(Backtrack.apply("Done. Scratch that, it's not done.", capitalizingSentenceStarts: false).text
            == "it's not done.")
    }

    @Test(arguments: [
        ("Hi Ann,\n\nThe report is late. Scratch that.", "Hi Ann,\n\n"),
        ("Hi Ann,\n\nScratch that.", "Hi Ann,"),
        ("Dear Ann,\nScratch that. Thanks.", "Dear Ann, Thanks."),
        ("Done.\nScratch that. thanks.", "Done. Thanks."),
        ("\nScratch that.", ""),
    ])
    func neverReachesPastALineBreakAndRightAfterOneRemovesOnlyIt(input: String, expected: String) {
        #expect(Backtrack.apply(input).text == expected)
    }
}

@Suite struct BacktrackPipelineTests {
    @Test(arguments: [
        ("Hi Ann. New paragraph. Send Tuesday. Scratch that. Send Wednesday.", "Hi Ann.\n\nSend Wednesday."),
        ("Hi Ann, new paragraph. Scratch that.", "Hi Ann,"),
        ("Hi Ann, new paragraph. The report is late. Scratch that.", "Hi Ann,\n\n"),
        ("Dear Ann, new line Scratch that. Thanks.", "Dear Ann, Thanks."),
        ("Um, done. Scratch that. Go.", "Go."),
    ])
    func runsAfterTheSpokenCommandsAndFillers(input: String, expected: String) {
        #expect(prose(input) == expected)
    }

    @Test(arguments: [
        ("git push. Scratch that. git status", "git status"),
        ("Deploy to staging, then email Ann. Scratch that. Email Bob.", "Email Bob"),
    ])
    func worksInATerminalWithoutAddingCapitals(input: String, expected: String) {
        #expect(TextPipeline.process(input, corrections: Replacements([]), style: .terminal) == expected)
    }

    @Test func aCorrectionCannotMakeTheCommand() {
        let corrections = Replacements.parse("scrap that => scratch that")
        #expect(TextPipeline.process("Done. Scrap that. Go.", corrections: corrections, style: .prose)
            == "Done. Scratch that. Go.")
    }

    @Test func reportsTheCountsAndNoText() {
        let fired = outcome("One. Two. Scratch that. Three. Scratch that.")
        #expect(fired.text == "One.")
        #expect(fired.scratches == 2)
        #expect(fired.scratchesLeftAsWords == 0)
        let atStart = outcome("Scratch that, we're going with plan B.")
        #expect(atStart.scratches == 0)
        #expect(atStart.scratchesLeftAsWords == 1)
    }

    @Test func nothingLeftAfterAScratchIsReported() {
        let scratched = outcome("Meet at 3 p.m. on Friday. Scratch that.")
        #expect(scratched.text == "")
        #expect(scratched.scratchedToNothing)
        let terminal = outcome("Meet at 3. Scratch that.", style: .terminal)
        #expect(terminal.text == "")
        #expect(terminal.scratchedToNothing)
    }

    @Test(arguments: ["Um, uh.", "Scratch that, um.", "Send it now. Scratch that. Go."])
    func otherResultsAreNotReportedAsScratchedToNothing(input: String) {
        #expect(!outcome(input).scratchedToNothing)
    }

    @Test(arguments: [
        "Send it Tuesday, scratch that, Wednesday.",
        "Send it to Ann, scratch that, to Bob.",
        "Send it Tuesday, scratch that.",
        "Send it Tuesday, SCRATCH THAT",
        "Send it Tuesday, scratch that! Wednesday.",
        "If it looks wrong, scratch that. Then rerun it.",
        "Pay $1,500, no wait, $900.",
        "Pay $1,500, No wait, $900.",
    ])
    func aCommandAfterACommaIsANearMiss(input: String) {
        let result = outcome(input)
        #expect(result.scratches == 0)
        #expect(result.scratchNearMiss)
    }

    @Test(arguments: [
        "The cat has fleas. Scratch that itch.",
        "Tuesday, scratch that itch.",
        "I'll scratch that off the list.",
        "There's no wait time.",
        "Tuesday, no wait time.",
        "No wait, I'll do it.",
        "Scratch that?",
        "Is it Tuesday, scratch that?",
        "Scratch that.",
        "Send it Tuesday. Scratch that. Send it Wednesday, scratch that, Thursday.",
    ])
    func otherTextOrAFiredCommandIsNotANearMiss(input: String) {
        #expect(!outcome(input).scratchNearMiss)
    }
}
