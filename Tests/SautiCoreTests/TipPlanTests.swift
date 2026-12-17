import Testing
@testable import SautiCore

@Suite struct TipPlanTests {
    /// A user who has dictated before: the first-paste mark is there.
    private static let dictated = [TipPlan.firstPasteID]

    /// Pastes with no other message until a tip comes, showing it; nil after `limit` pastes.
    private func nextTip(_ plan: inout TipPlan, limit: Int = 20) -> TipPlan.Tip? {
        for _ in 0..<limit {
            if let tip = plan.afterPaste(raisedMessage: false) {
                plan.didShow(tip)
                return tip
            }
        }
        return nil
    }

    @Test func theReadyHintShowsOnceALaunchUntilTheFirstPaste() {
        var plan = TipPlan(shown: [], canSave: true)
        #expect(plan.engineReady(hasWarnings: false, trigger: .fn) == "Ready: hold Fn (🌐) and speak")
        #expect(plan.engineReady(hasWarnings: false, trigger: .fn) == nil)
        var nextLaunch = TipPlan(shown: [], canSave: true)
        #expect(nextLaunch.engineReady(hasWarnings: false, trigger: .rightOption) == "Ready: hold Right Option and speak")
        var dictated = TipPlan(shown: Self.dictated, canSave: true)
        #expect(dictated.engineReady(hasWarnings: false, trigger: .fn) == nil)
    }

    @Test func theReadyHintWaitsWhileAWarningShows() {
        var plan = TipPlan(shown: [], canSave: true)
        #expect(plan.engineReady(hasWarnings: true, trigger: .fn) == nil)
        #expect(plan.engineReady(hasWarnings: false, trigger: .fn) != nil)
    }

    @Test func theFirstPasteEverGivesNoTipAndEndsTheReadyHint() {
        var plan = TipPlan(shown: [], canSave: true)
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.shown == [TipPlan.firstPasteID])
        #expect(plan.engineReady(hasWarnings: false, trigger: .fn) == nil)
    }

    /// Such as a copy that asks for Command+V: the "Ready" hint still has something to teach.
    @Test func aFirstPasteThatRaisedAnotherMessageDoesNotCountAsTheFirst() {
        var plan = TipPlan(shown: [], canSave: true)
        #expect(plan.afterPaste(raisedMessage: true) == nil)
        #expect(plan.shown == [])
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.shown == [TipPlan.firstPasteID])
    }

    @Test func aTipNeedsTwoPastesSinceTheFirstPasteOrTheLastTip() {
        var plan = TipPlan(shown: [], canSave: true)
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.afterPaste(raisedMessage: false) == .newLine)
        plan.didShow(.newLine)
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.afterPaste(raisedMessage: false) == .scratchThat)
    }

    @Test func aLaterLaunchOffersATipAtItsSecondPaste() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        #expect(plan.afterPaste(raisedMessage: false) == nil)
        #expect(plan.afterPaste(raisedMessage: false) == .newLine)
    }

    @Test func aTipThePillDroppedIsOfferedAgainAtTheNextPaste() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        _ = plan.afterPaste(raisedMessage: false)
        #expect(plan.afterPaste(raisedMessage: false) == .newLine)
        #expect(plan.afterPaste(raisedMessage: false) == .newLine)
        #expect(plan.shown == Self.dictated)
    }

    @Test func aDictationThatRaisedAnotherMessageGetsNoTip() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        _ = plan.afterPaste(raisedMessage: false)
        #expect(plan.afterPaste(raisedMessage: true) == nil)
        #expect(plan.afterPaste(raisedMessage: false) == .newLine)
    }

    @Test func atMostTwoTipsALaunch() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        #expect(nextTip(&plan) == .newLine)
        #expect(nextTip(&plan) == .scratchThat)
        #expect(nextTip(&plan, limit: 100) == nil)
        var nextLaunch = TipPlan(shown: plan.shown, canSave: true)
        #expect(nextTip(&nextLaunch) == .handsFree)
    }

    @Test func theTipsComeInOrderAndEachOnlyOnceOverManyLaunches() {
        var shown = Self.dictated
        var seen: [TipPlan.Tip] = []
        for _ in 0..<10 {
            var plan = TipPlan(shown: shown, canSave: true)
            while let tip = nextTip(&plan) { seen.append(tip) }
            shown = plan.shown
        }
        #expect(seen == TipPlan.Tip.allCases)
    }

    @Test func atMostFiveTipsEverCountingIdsFromOtherBuilds() {
        let other = ["a", "b", "c", "d", "e"]
        var plan = TipPlan(shown: Self.dictated + other, canSave: true)
        #expect(nextTip(&plan, limit: 100) == nil)
        var fewer = TipPlan(shown: Self.dictated + other.dropLast(), canSave: true)
        #expect(nextTip(&fewer) == .newLine)
    }

    @Test func theReadyMarkAndTheCommandHintDoNotCountAgainstTheFive() {
        let four = [TipPlan.Tip.newLine, .scratchThat, .handsFree, .pasteLast].map(\.rawValue)
        var plan = TipPlan(shown: Self.dictated + [TipPlan.commandHintID] + four, canSave: true)
        #expect(nextTip(&plan) == .menu)
    }

    @Test func aFeatureAlreadyUsedIsSkippedAndMarkedOnce() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        plan.used(.newLine)
        plan.used(.newLine)
        #expect(plan.shown == Self.dictated + ["new-line"])
        #expect(nextTip(&plan) == .scratchThat)
    }

    @Test func idsFromOtherBuildsStayInPlace() {
        var plan = TipPlan(shown: ["from-a-later-build"] + Self.dictated, canSave: true)
        plan.used(.handsFree)
        #expect(nextTip(&plan) == .newLine)
        #expect(plan.shown == ["from-a-later-build", "ready", "hands-free", "new-line"])
    }

    @Test func theCommandHintShowsOnceEver() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        #expect(plan.commandHint(raisedMessage: false) == "To remove a sentence, pause and say “scratch that” on its own")
        #expect(plan.commandHint(raisedMessage: false) == nil)
        #expect(plan.shown == Self.dictated + [TipPlan.commandHintID])
        var nextLaunch = TipPlan(shown: plan.shown, canSave: true)
        #expect(nextLaunch.commandHint(raisedMessage: false) == nil)
    }

    @Test func theCommandHintWaitsForADictationThatRaisedNoOtherMessage() {
        var plan = TipPlan(shown: Self.dictated, canSave: true)
        #expect(plan.commandHint(raisedMessage: true) == nil)
        #expect(plan.shown == Self.dictated)
        #expect(plan.commandHint(raisedMessage: false) == TipPlan.commandHintText)
    }

    /// Writing the ids would save over a settings.json that could not be read.
    @Test func nothingShowsOrChangesWhenSettingsCannotBeSaved() {
        var plan = TipPlan(shown: [], canSave: false)
        #expect(plan.engineReady(hasWarnings: false, trigger: .fn) == nil)
        plan.used(.handsFree)
        #expect(nextTip(&plan, limit: 100) == nil)
        #expect(plan.commandHint(raisedMessage: false) == nil)
        #expect(plan.shown == [])
    }

    @Test(arguments: TriggerKey.allCases)
    func everyMessageFitsOneShortPillLine(trigger: TriggerKey) {
        let texts = TipPlan.Tip.allCases.map { $0.text(trigger: trigger) }
            + [TipPlan.readyText(trigger: trigger), TipPlan.commandHintText]
        for text in texts {
            #expect(!text.isEmpty)
            #expect(text.count <= 65, "\(text)")
            #expect(NoticeLayout.duration(for: text) < 6)
        }
        #expect(TipPlan.Tip.handsFree.text(trigger: trigger).contains(trigger.label))
        #expect(TipPlan.Tip.menu.text(trigger: trigger).hasSuffix(CheatSheet.menuTitle))
    }
}
