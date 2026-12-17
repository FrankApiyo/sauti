import Testing
@testable import SautiCore

@Suite struct FillerRemovalTests {
    @Test(arguments: [
        ("Um, I think we should ship it.", "I think we should ship it."),
        ("So, um, I think we should ship it.", "So, I think we should ship it."),
        ("I uh think uh we should", "I think we should"),
        ("Erm. Push the branch.", "Push the branch."),
        ("Hmm, okay.", "Okay."),
        ("umm uhh", ""),
    ])
    func removesStandaloneFillers(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    @Test(arguments: [
        ("Done. Um, next we deploy.", "Done. Next we deploy."),
        ("Really? Um, okay then", "Really? Okay then"),
        ("Great! Uh, next one", "Great! Next one"),
        ("Hello\num, next", "Hello\nNext"),
        ("Done. Um, uh, next", "Done. Next"),
        ("Sawa. Um, émile will come.", "Sawa. Émile will come."),
        ("Plan A. Um, then we go", "Plan A. Then we go"),
        ("I need vitamin C. Um, then I feel better.", "I need vitamin C. Then I feel better."),
        ("A. Um, first option", "A. First option"),
        ("\"Um, the build is down,\" he said.", "\"The build is down,\" he said."),
        ("- um, next item", "- Next item"),
    ])
    func capitalisesTheWordAfterAFillerAtASentenceStart(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    @Test(arguments: [
        ("Um, let's meet at ten a.m. tomorrow.", "Let's meet at ten a.m. tomorrow."),
        ("Um, use a tool, e.g. ripgrep, for this.", "Use a tool, e.g. ripgrep, for this."),
        ("Check the logs, e.g. sentry um and grafana.", "Check the logs, e.g. sentry and grafana."),
        ("um run it. then stop", "Run it. then stop"),
        ("Wait... um, then we go.", "Wait... then we go."),
        ("Wait\u{2026} um, then we go.", "Wait\u{2026} then we go."),
        ("See e.g. um, the logs", "See e.g. the logs"),
        ("Meet at 10 a.m. um, then we go", "Meet at 10 a.m. then we go"),
        ("He said \"um, yes\" quietly", "He said \"yes\" quietly"),
    ])
    func leavesOtherWordsLowercase(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    @Test(arguments: [
        ("Okay, um.", "Okay."),
        ("Yes uhm okay", "Yes okay"),
    ])
    func tidiesWhatAFillerLeavesBehind(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    /// Only the first letter of a filler may be a capital: "HMM", "UM" or "AH" is a name or a unit.
    @Test(arguments: [
        "We should train an HMM on this data.", "UM is closed today.", "She studies at UM in Ann Arbor.",
        "The battery is rated 5 AH at most.", "UHM and ERM are the codes.", "Press uM twice.",
    ])
    func keepsAFillerWrittenWithAnotherCapital(input: String) {
        #expect(TextRules.removeFillers(input) == input)
    }

    @Test(arguments: [("Um, ok.", "Ok."), ("Hmm, ok.", "Ok."), ("Ah, ok.", "Ok."), ("Erm, ok.", "Ok."), ("Uh, ok.", "Ok.")])
    func removesAFillerWithACapitalFirstLetter(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    @Test(arguments: [
        ("So, um, the API. Um. Done.", "So, the API. Done."),
        ("Say it. Um... ok.", "Say it. Ok."),
        ("Done. Uh? Next.", "Done. Next."),
        ("Done! Hmm\u{2026} next.", "Done! Next."),
        ("Um. Hello.", "Hello."),
        ("We ship it um. Then we go.", "We ship it. Then we go."),
        ("Done. Um .env is set.", "Done. .env is set."),
        ("\u{2026} and then, um, done.", "\u{2026} and then, done."),
        ("Wait... Um. Next.", "Wait... Next."),
        ("Wait\u{2026} Um. Next.", "Wait\u{2026} Next."),
        ("Meet at 5 p.m. Um. Next.", "Meet at 5 p.m. Next."),
        ("Wait... um, next.", "Wait... next."),
    ])
    func aFillerSpokenAsASentenceTakesItsStopWithIt(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }

    @Test(arguments: [
        ("so, um, the api. um. done.", "so, the api. done."),
        ("done. uh? next", "done. next"),
        ("done. um .env is set", "done. .env is set"),
        ("wait... um. next", "wait... next"),
    ])
    func aFillerSpokenAsASentenceTakesItsStopWithItWithoutCapitals(input: String, expected: String) {
        #expect(TextRules.removeFillers(input, capitalizingSentenceStarts: false) == expected)
    }

    @Test(arguments: ["run it. then stop", "Use the x-um flag", "", "   "])
    func leavesTextWithoutAStandaloneFillerUnchanged(input: String) {
        #expect(TextRules.removeFillers(input) == input)
    }

    @Test func fillerBeforeAQuotedFullStopLeavesNoSpace() {
        #expect(TextRules.removeFillers("He said \"yes um.\" and left.") == "He said \"yes.\" and left.")
    }

    @Test func handlesALongDictation() {
        let input = String(repeating: "Um, ship it now. ", count: 1250)
        let expected = Array(repeating: "Ship it now.", count: 1250).joined(separator: " ")
        var output = ""
        let elapsed = ContinuousClock().measure { output = TextRules.removeFillers(input) }
        #expect(output == expected)
        #expect(elapsed < .seconds(1))
    }

    @Test(arguments: ["The umbrella is here.", "Uhuru Park", "Ahmed said hmmm-ish", "The hummingbird"])
    func keepsWordsThatContainFillers(input: String) {
        #expect(TextRules.removeFillers(input) == input)
    }

    @Test func fillerBeforeFullStopKeepsTheFullStop() {
        #expect(TextRules.removeFillers("Let's go um. Then we leave.") == "Let's go. Then we leave.")
    }

    @Test func millimetresAreNotFillers() {
        #expect(TextRules.removeFillers("Cut it to 5 mm wide.") == "Cut it to 5 mm wide.")
    }

    @Test func sentenceAfterRemovedFillerIsCapitalised() {
        #expect(TextRules.removeFillers("Done. Um, next we deploy.") == "Done. Next we deploy.")
    }

    /// The sentence-start case goes through `capitalizingFirstCharacter`, the text-start case through `capitalizeLineStarts`.
    @Test(arguments: [
        ("Um, iPhone sales are up.", "iPhone sales are up."),
        ("Thanks. Um, iOS is updated.", "Thanks. iOS is updated."),
        ("Done. Uh, macOS is out.", "Done. macOS is out."),
        ("Hello\num, eBay listing", "Hello\neBay listing"),
    ])
    func keepsAMixedCaseWordAfterAFiller(input: String, expected: String) {
        #expect(TextRules.removeFillers(input) == expected)
    }
}

@Suite struct SpokenCommandTests {
    @Test(arguments: [
        ("Hello new line world", "Hello\nWorld"),
        ("Hello. New line. World.", "Hello.\nWorld."),
        ("First point new paragraph second point", "First point\n\nSecond point"),
        ("Dear team, new paragraph, thanks", "Dear team,\n\nThanks"),
        ("Line one newline line two", "Line one\nLine two"),
        ("Thank her new line Best regards", "Thank her\nBest regards"),
        ("Item one new line item two", "Item one\nItem two"),
        ("Yes or no new paragraph Best regards", "Yes or no\n\nBest regards"),
        ("The answer is no new line Thanks", "The answer is no\nThanks"),
        ("I'll take those new line Cheers", "I'll take those\nCheers"),
        ("I'll take these new line Cheers", "I'll take these\nCheers"),
        ("Pick any new line Cheers", "Pick any\nCheers"),
        ("I'll have some new line Cheers", "I'll have some\nCheers"),
        ("The choice is his new line Regards", "The choice is his\nRegards"),
        ("Thanks new line Of course I will send it.", "Thanks\nOf course I will send it."),
        ("Dear team new paragraph of course we can ship it.", "Dear team\n\nOf course we can ship it."),
    ])
    func convertsLineBreakCommands(input: String, expected: String) {
        #expect(TextRules.applySpokenCommands(input) == expected)
    }

    @Test(arguments: [
        ("New paragraph.", "\n\n"),
        ("New line", "\n"),
        ("Buy milk, new line", "Buy milk,\n"),
        ("New line. Thanks.", "\nThanks."),
        ("Thanks for the review. New paragraph.", "Thanks for the review.\n\n"),
        ("Hello new line world,", "Hello\nWorld,"),
    ])
    func keepsTheBreakOfACommandAtEitherEnd(input: String, expected: String) {
        #expect(TextRules.applySpokenCommands(input) == expected)
    }

    @Test(arguments: [("Hi John, new paragraph", "Hi John,\n\n"), ("Item one, new line", "Item one,\n")])
    func keepsTheCommaBeforeACommandAtTheEndAsInTheMiddle(input: String, expected: String) {
        #expect(TextRules.applySpokenCommands(input) == expected)
        #expect(TextRules.applySpokenCommands(input + " thanks").hasPrefix(expected))
    }

    @Test(arguments: ["hello , world", "", "   "])
    func leavesTextWithoutACommandUnchanged(input: String) {
        #expect(TextRules.applySpokenCommands(input) == input)
    }

    @Test(arguments: [
        ("Okay. New line eBay listing is live.", "Okay.\neBay listing is live."),
        ("Okay new paragraph iPhone sales", "Okay\n\niPhone sales"),
    ])
    func keepsAMixedCaseWordAfterACommand(input: String, expected: String) {
        #expect(TextRules.applySpokenCommands(input) == expected)
    }

    @Test func leavesOrdinaryUseOfWordsAlone() {
        #expect(TextRules.applySpokenCommands("We need a new linear model") == "We need a new linear model")
    }

    @Test(arguments: [
        "a", "an", "the", "this", "that", "my", "your", "our", "their", "its",
        "another", "each", "every", "trailing", "extra", "blank", "empty", "missing",
    ])
    func keepsTheWordsAfterADeterminer(word: String) {
        for text in ["Add \(word) newline here", "Add \(word) new line here", "Start \(word) new paragraph here"] {
            #expect(TextRules.applySpokenCommands(text) == text)
        }
    }

    @Test(arguments: [
        "We are launching a new line of shoes in March.",
        "Print new line of text",
        "Count newline characters in the file",
        "Count newline character codes",
        "Strip newline chars first",
        "Use newline-delimited JSON",
        "Write new paragraph of the contract",
    ])
    func keepsTheWordsBeforeOfOrCharacters(text: String) {
        #expect(TextRules.applySpokenCommands(text) == text)
    }
}

@Suite struct NormalizationTests {
    @Test(arguments: [
        ("hello  world", "hello world"),
        ("hello , world .", "hello, world."),
        (" leading and trailing ", "leading and trailing"),
        ("a\n  b", "a\nb"),
        (",, starts badly", "starts badly"),
        ("a,, b", "a, b"),
    ])
    func tidiesWhitespaceAndPunctuation(input: String, expected: String) {
        #expect(TextRules.normalize(input) == expected)
    }

    @Test(arguments: [".", ",", ";", ":", "!", "?"])
    func keepsPunctuationThatStartsAWord(mark: String) {
        #expect(TextRules.normalize("Use the \(mark)x form") == "Use the \(mark)x form")
        #expect(TextRules.normalize("\(mark)x is here") == "\(mark)x is here")
        #expect(TextRules.normalize("one\n\(mark)x is here") == "one\n\(mark)x is here")
    }

    @Test(arguments: [
        ("Port it to the .NET runtime.", "Port it to the .NET runtime."),
        ("Thanks :)", "Thanks :)"),
        ("wait ...", "wait..."),
        ("really ?!", "really?!"),
        ("Okay , .", "Okay."),
        (". , Starts badly", "Starts badly"),
        ("He said \"yes .\" and left.", "He said \"yes.\" and left."),
        ("She said \u{201C}yes .\u{201D} and left.", "She said \u{201C}yes.\u{201D} and left."),
        ("Open ../config/app.json now", "Open ../config/app.json now"),
        ("cd ../src", "cd ../src"),
    ])
    func removesSpaceOnlyBeforeStandAlonePunctuation(input: String, expected: String) {
        #expect(TextRules.normalize(input) == expected)
    }

    @Test func capitalizesStartOfTextAndLines() {
        #expect(TextRules.capitalizeLineStarts("ok then\nnext one") == "Ok then\nNext one")
    }

    @Test func doesNotCapitalizeLowercaseIdentifiersMidSentence() {
        #expect(TextRules.capitalizeLineStarts("Run kubectl get pods") == "Run kubectl get pods")
    }

    @Test func leavesALineThatStartsWithAMixedCaseWord() {
        #expect(TextRules.capitalizeLineStarts("iPhone sales\nmacOS is out\nnext one") == "iPhone sales\nmacOS is out\nNext one")
    }
}

@Suite struct ReplacementTests {
    private let rules = Replacements([
        .init(spoken: ["rip grep", "rip g rep"], written: "ripgrep"),
        .init(spoken: ["o i d c"], written: "OIDC"),
        .init(spoken: ["my email"], written: "me@example.com"),
        .init(spoken: ["pr"], written: "PR"),
    ])

    @Test func replacesCaseInsensitivelyOnWordBoundaries() {
        #expect(rules.apply("Open a PR against Rip Grep today") == "Open a PR against ripgrep today")
        #expect(rules.apply("Set up o i d c login") == "Set up OIDC login")
        #expect(rules.apply("pr review") == "PR review")
    }

    @Test func toleratesExtraSpacesAndHyphensBetweenSpokenWords() {
        #expect(rules.apply("rip-g  rep is slow") == "ripgrep is slow")
    }

    @Test(arguments: ["\n", "\n\n", "\r\n", " \n "])
    func doesNotMatchAcrossALineBreak(lineBreak: String) {
        let text = "rip g\(lineBreak)rep"
        #expect(Replacements.parse("rip g rep => ripgrep").apply(text) == text)
    }

    @Test func matchesAcrossATab() {
        #expect(Replacements.parse("rip g rep => ripgrep").apply("rip g\trep") == "ripgrep")
    }

    @Test func doesNotTouchSubstrings() {
        #expect(rules.apply("A practical approach") == "A practical approach")
        #expect(Replacements([.init(spoken: ["data"], written: "DATA")]).apply("metadata and data") == "metadata and DATA")
    }

    @Test func longerPhrasesWinOverShorterOnes() {
        let r = Replacements([.init(spoken: ["new york"], written: "NY"), .init(spoken: ["new york city"], written: "NYC")])
        #expect(r.apply("new york city and new york") == "NYC and NY")
    }

    @Test func listsEachWrittenFormOnceInTheVocabulary() {
        let r = Replacements([.init(spoken: ["sub agent"], written: "subagent"), .init(spoken: ["sub a gent"], written: "subagent")])
        #expect(r.vocabulary == ["subagent"])
    }

    @Test func parsesUnusualLines() {
        #expect(Replacements.parse("a => b => c").apply("say a") == "say b => c")
        #expect(Replacements.parse("=> x").entries.isEmpty)
        #expect(Replacements.parse("one => 1\r\ntwo => 2\r\n").apply("one two") == "1 2")
    }

    @Test(arguments: ["'", "\u{2019}", "\u{2018}"], ["'", "\u{2019}", "\u{2018}"])
    func anApostropheMatchesEachOtherApostrophe(inFile: String, inText: String) {
        let r = Replacements.parse("o\(inFile)reilly => O'Reilly")
        #expect(r.apply("ask o\(inText)reilly today") == "ask O'Reilly today")
    }

    @Test func curlyAndStraightApostrophesMatchInAPhrase() {
        #expect(Replacements.parse("I\u{2019}m gonna => I am going to").apply("I'm gonna go") == "I am going to go")
        #expect(Replacements.parse("I'm gonna => I am going to").apply("I\u{2019}m gonna go") == "I am going to go")
    }

    @Test func treatsReplacementTextLiterally() {
        let r = Replacements([.init(spoken: ["dollar sign"], written: "$1 \\n")])
        #expect(r.apply("type dollar sign") == "type $1 \\n")
    }

    @Test func parsesCorrectionsFile() {
        let r = Replacements.parse("""
        # spoken forms => written form
        rip grep, rip g rep => ripgrep

        git hub=>GitHub
        not a rule
        """)
        #expect(r.apply("fix rip g rep and git hub") == "fix ripgrep and GitHub")
        #expect(r.vocabulary == ["ripgrep", "GitHub"])
    }

    @Test func exposesVocabularyHints() {
        #expect(rules.vocabulary == ["ripgrep", "OIDC", "me@example.com", "PR"])
    }

    @Test func aLaterLineForTheSameSpokenFormWins() {
        let r = Replacements.parse("rip grep => ripgrep\nRip Grep => RipGrep")
        #expect(r.apply("open rip grep") == "open RipGrep")
        #expect(r.vocabulary == ["RipGrep"])
    }

    @Test(arguments: [
        ("sub-agent => subagent\nsub agent => SubAgent", "a sub agent"),
        ("sub agent => subagent\nsub-agent => SubAgent", "a sub-agent"),
        ("o'reilly => oreilly\nO\u{2019}Reilly => SubAgent", "a o'reilly"),
        ("sub  agent => subagent\nSUB AGENT => SubAgent", "a sub agent"),
    ])
    func spokenFormsThatMatchTheSameWordsAreTheSameForm(file: String, text: String) {
        #expect(Replacements.parse(file).apply(text) == "a SubAgent")
    }

    @Test func onlyTheRepeatedSpokenFormMovesToTheLaterLine() {
        let r = Replacements.parse("post gres, postgres QL => PostgreSQL\npost gres => Postgres")
        #expect(r.entries == [.init(spoken: ["postgres QL"], written: "PostgreSQL"), .init(spoken: ["post gres"], written: "Postgres")])
        #expect(r.apply("say postgres QL and post gres") == "say PostgreSQL and Postgres")
    }

    @Test func aLineAppendedToTheDefaultsOverridesThem() {
        let r = Replacements.parse(DefaultLists.corrections + "git hub => Github\n")
        #expect(r.apply("open git hub") == "open Github")
        #expect(!r.vocabulary.contains("GitHub"))
    }

    @Test(arguments: ["rip\tgrep", "rip\u{00A0}grep", "rip \u{00A0} grep", "rip\u{2009}grep"])
    func anyKindOfSpaceInTheFileSeparatesSpokenWords(spoken: String) {
        #expect(Replacements.parse("\(spoken) => ripgrep").apply("open rip grep") == "open ripgrep")
    }

    @Test(arguments: [("cafe\u{0301}", "caf\u{00E9}"), ("caf\u{00E9}", "cafe\u{0301}")])
    func composedAndDecomposedAccentsMatchEachOther(inFile: String, inText: String) {
        let out = Replacements.parse("\(inFile) bar => Bar!").apply("the \(inText) bar")
        #expect(out.unicodeScalars.elementsEqual("the Bar!".unicodeScalars))
    }

    @Test(arguments: ["cafe\u{0301} latte", "1 \u{212B} wide"])
    func returnsTheTextAsItIsWhenNothingMatches(text: String) {
        let out = Replacements.parse("rip grep => ripgrep").apply(text)
        #expect(out.unicodeScalars.elementsEqual(text.unicodeScalars))
    }

    @Test func punctuationOnlySpokenFormIsIgnored() {
        let r = Replacements([.init(spoken: ["-"], written: "dash")])
        #expect(r.apply("Hello. Use a-b.") == "Hello. Use a-b.")
    }
}

@Suite struct AppStyleTests {
    @Test func classifiesKnownApps() {
        #expect(AppStyle.forBundle("com.apple.Terminal") == .terminal)
        #expect(AppStyle.forBundle("com.mitchellh.ghostty") == .terminal)
        #expect(AppStyle.forBundle("com.tinyspeck.slackmacgap") == .chat)
        #expect(AppStyle.forBundle("net.whatsapp.WhatsApp") == .chat)
        #expect(AppStyle.forBundle("com.apple.mail") == .prose)
        #expect(AppStyle.forBundle(nil) == .prose)
    }

    @Test(arguments: ["dev.zed.Zed", "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.jetbrains.intellij"])
    func codeEditorsGetProse(bundle: String) {
        #expect(AppStyle.forBundle(bundle) == .prose)
    }

    @Test func chatAndTerminalDropTrailingPeriodOfASingleSentence() {
        #expect(AppStyle.chat.finish("Sounds good.") == "Sounds good")
        #expect(AppStyle.terminal.finish("Run the tests.") == "Run the tests")
        #expect(AppStyle.chat.finish("Sounds good. See you then.") == "Sounds good. See you then.")
        #expect(AppStyle.chat.finish("Really?") == "Really?")
        #expect(AppStyle.prose.finish("Sounds good.") == "Sounds good.")
    }

    @Test(arguments: ["\n", "\n\n", "\r\n", "\r", "\u{2028}", "\u{2029}", " \n "])
    func terminalJoinsLinesWithASpace(lineBreak: String) {
        #expect(AppStyle.terminal.finish("git stash\(lineBreak)git pull") == "git stash git pull")
        #expect(AppStyle.terminal.finish("\(lineBreak)git pull\(lineBreak)") == "git pull")
        #expect(AppStyle.chat.finish("git stash\(lineBreak)git pull") == "git stash\(lineBreak)git pull")
        #expect(AppStyle.prose.finish("git stash\(lineBreak)git pull") == "git stash\(lineBreak)git pull")
    }

    @Test func onlyATerminalCapitalisesNoSentenceStart() {
        #expect(AppStyle.prose.capitalizesSentenceStarts)
        #expect(AppStyle.chat.capitalizesSentenceStarts)
        #expect(!AppStyle.terminal.capitalizesSentenceStarts)
    }

    @Test func eachRuleCanLeaveSentenceStartsAlone() {
        #expect(TextRules.removeFillers("Done. Um, next. um ok", capitalizingSentenceStarts: false) == "Done. next. ok")
        #expect(TextRules.applySpokenCommands("ls new line pwd", capitalizingSentenceStarts: false) == "ls\npwd")
        #expect(Replacements.parse("pseudo => sudo").apply("Pseudo apt", capitalizingSentenceStarts: false) == "sudo apt")
    }

    @Test(arguments: ["\n", "\n\n", "Buy milk\n", "\nThanks"])
    func terminalTrimsTheBreaksAtEitherEnd(text: String) {
        #expect(AppStyle.terminal.finish(text) == text.trimmingCharacters(in: .newlines))
    }

    @Test(arguments: ["Go with plan B.", "I need vitamin C.", "A."])
    func aOneLetterWordEndsASentence(text: String) {
        #expect(AppStyle.chat.finish(text) == String(text.dropLast()))
    }

    @Test func chatKeepsTheFullStopOfMoreThanOneLine() {
        #expect(AppStyle.chat.finish("Line one\nLine two.") == "Line one\nLine two.")
    }

    @Test(arguments: ["Meet at 10 a.m.", "Meet at 10 p.m.", "Use a tool, e.g.", "Use a tool, i.e.", "Made in the U.S."])
    func chatAndTerminalKeepTheDotOfAnAbbreviation(text: String) {
        #expect(AppStyle.chat.finish(text) == text)
        #expect(AppStyle.terminal.finish(text) == text)
    }

    @Test func ellipsisSurvivesChatStyle() {
        #expect(AppStyle.chat.finish("Wait...") == "Wait...")
    }
}

@Suite struct TextPipelineTests {
    @Test func appliesEveryStepInOrder() {
        let corrections = Replacements([.init(spoken: ["rip grep"], written: "ripgrep")])
        let out = TextPipeline.process("Um, open a PR on rip grep. New line. Thanks.", corrections: corrections, style: .chat)
        #expect(out == "Open a PR on ripgrep.\nThanks.")
    }

    @Test func terminalTextHasNoLineBreak() {
        let out = TextPipeline.process("git status new line git push", corrections: Replacements([]), style: .terminal)
        #expect(out == "git status git push")
    }

    @Test(arguments: [
        ("Cube cuttle get pods.", "kubectl get pods", "Kubectl get pods."),
        ("Pseudo apt update.", "sudo apt update", "Sudo apt update."),
        ("Um, kubectl get pods.", "kubectl get pods", "Kubectl get pods."),
        ("Done. Um, next one.", "Done. next one.", "Done. Next one."),
        ("Ls new line pwd", "Ls pwd", "Ls\nPwd"),
    ])
    func onlyATerminalLeavesTheCaseOfASentenceStartAlone(input: String, terminal: String, prose: String) {
        let corrections = Replacements.parse("cube cuttle => kubectl\npseudo => sudo")
        #expect(TextPipeline.process(input, corrections: corrections, style: .terminal) == terminal)
        #expect(TextPipeline.process(input, corrections: corrections, style: .prose) == prose)
    }

    @Test func chatStyleDropsPeriodOfOneSentence() {
        #expect(TextPipeline.process("Sounds good.", corrections: Replacements([]), style: .chat) == "Sounds good")
    }

    @Test func correctionThatStartsWithPunctuationKeepsItsSpace() {
        let corrections = Replacements.parse("dot env => .env")
        #expect(TextPipeline.process("Open the dot env file.", corrections: corrections, style: .prose) == "Open the .env file.")
        #expect(TextPipeline.process("dot env is missing", corrections: corrections, style: .prose) == ".env is missing")
    }

    @Test func writesACorrectionLiterallyAfterTheCommandsRan() {
        #expect(TextPipeline.process("type nl here", corrections: Replacements.parse("nl => new line"), style: .prose)
            == "type new line here")
    }

    @Test func tidiesTheTextACorrectionLeaves() {
        #expect(TextPipeline.process("Hello full stop", corrections: Replacements.parse("full stop => ."), style: .prose)
            == "Hello.")
    }

    @Test(arguments: [
        ("New paragraph.", "\n\n"),
        ("New line", "\n"),
        ("Buy milk, new line", "Buy milk,\n"),
        ("First item, new line.", "First item,\n"),
        ("Buy milk new line", "Buy milk\n"),
        ("Hello new line .", "Hello\n"),
        ("New line. Thanks.", "\nThanks."),
        ("New paragraph. Thanks for the review.", "\n\nThanks for the review."),
        ("Thanks for the review. New paragraph.", "Thanks for the review.\n\n"),
        ("Um, new line", "\n"),
    ])
    func keepsTheBreakOfACommandAtEitherEnd(input: String, expected: String) {
        #expect(TextPipeline.process(input, corrections: Replacements([]), style: .prose) == expected)
    }

    @Test(arguments: [
        ("New paragraph.", ""),
        ("Buy milk, new line", "Buy milk,"),
        ("New line. Thanks.", "Thanks"),
    ])
    func terminalTextDropsTheBreakOfACommandAtEitherEnd(input: String, expected: String) {
        #expect(TextPipeline.process(input, corrections: Replacements([]), style: .terminal) == expected)
    }

    @Test func correctionsAndTidyingRunBetweenTheKeptBreaks() {
        let corrections = Replacements.parse(DefaultLists.corrections)
        #expect(TextPipeline.process("New line sub agent is down , new line", corrections: corrections, style: .prose)
            == "\nSubagent is down,\n")
    }

    @Test func aBreakTheEngineWroteAtEitherEndIsDropped() {
        #expect(TextPipeline.process("\n hello there \n", corrections: Replacements([]), style: .prose) == "hello there")
    }

    @Test(arguments: ["", "  \n "])
    func blankInputGivesEmptyText(input: String) {
        #expect(TextPipeline.process(input, corrections: Replacements([]), style: .prose) == "")
    }

    @Test func emptyAfterCleanupStaysEmpty() {
        #expect(TextPipeline.process("Um, uh.", corrections: Replacements([]), style: .prose) == "")
    }
}
