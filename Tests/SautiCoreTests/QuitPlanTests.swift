import Testing
@testable import SautiCore

@Suite struct QuitPlanTests {
    @Test func nothingOpenQuitsAtOnce() {
        let plan = QuitPlan.decide(recording: false, dictationsPending: false, restorePending: false)
        #expect(plan.steps == [])
    }

    /// The user's clipboard is put back before Sauti exits.
    @Test func aPendingClipboardRestoreRunsBeforeAnImmediateQuit() {
        let plan = QuitPlan.decide(recording: false, dictationsPending: false, restorePending: true)
        #expect(plan.steps == [.restoreClipboard])
    }

    /// Dictations still being transcribed are waited for; one finished while waiting
    /// may borrow the clipboard, so the restore comes last.
    @Test func pendingDictationsAreAwaitedThenTheClipboardIsRestored() {
        let plan = QuitPlan.decide(recording: false, dictationsPending: true, restorePending: false)
        #expect(plan.steps == [.awaitDictations, .restoreClipboard])
    }

    @Test func anOpenRecordingIsFinishedAndAwaited() {
        let plan = QuitPlan.decide(recording: true, dictationsPending: false, restorePending: true)
        #expect(plan.steps == [.finishRecording, .awaitDictations, .restoreClipboard])
    }

    @Test func theWaitEndsBeforeTheBuildScriptGivesUp() {
        #expect(QuitPlan.longestWait < 5)
    }
}

@Suite struct QuitWaitTests {
    /// A quit must not wait for a transcription stuck behind a model download.
    @Test func theWaitEndsAtItsCapWhileTheTaskRunsOn() async {
        let slow = Task { _ = try? await Task.sleep(for: .seconds(30)) }
        let start = ContinuousClock.now
        let finished = await QuitPlan.wait(for: slow, atMost: 0.2)
        let waited = start.duration(to: .now)
        #expect(!finished)
        #expect(waited < .seconds(10))
        slow.cancel()
    }

    @Test func aTaskThatEndsInTimeIsReportedFinished() async {
        let quick = Task { _ = try? await Task.sleep(for: .milliseconds(10)) }
        #expect(await QuitPlan.wait(for: quick, atMost: 5))
    }

    /// The cap still fires after the task ends; resuming the wait a second time would crash.
    @Test func aTaskThatFinishesBeforeTheCapResumesTheWaitOnce() async {
        let quick = Task {}
        #expect(await QuitPlan.wait(for: quick, atMost: 0.05))
        try? await Task.sleep(for: .milliseconds(300))
    }
}

@Suite struct QuitRestoreWaitTests {
    @Test func aRecentPasteGetsTheRestOfThePasteDelay() {
        let wait = QuitPlan.restoreWait(sinceLastPaste: 0.2, budgetLeft: 4)
        #expect(abs(wait - (ClipboardPolicy.pasteRestoreDelay - 0.2)) < 0.001)
    }

    @Test func thePasteDelayNeverOutlastsTheQuitBudget() {
        #expect(QuitPlan.restoreWait(sinceLastPaste: 0, budgetLeft: 0.5) == 0.5)
        #expect(QuitPlan.restoreWait(sinceLastPaste: 0, budgetLeft: -1) == 0)
    }

    @Test func anOldPasteOrNoPasteRestoresAtOnce() {
        #expect(QuitPlan.restoreWait(sinceLastPaste: 5, budgetLeft: 4) == 0)
        #expect(QuitPlan.restoreWait(sinceLastPaste: nil, budgetLeft: 4) == 0)
    }
}
