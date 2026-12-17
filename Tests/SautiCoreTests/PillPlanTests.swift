import Testing
@testable import SautiCore

@Suite struct PillPlanTests {
    private let short = "No speech heard"
    private let long = "Secure input is on (password field or secure keyboard entry): copied, press Cmd+V"
    private let lost = "Dictation lost: the speech model did not load. Retry from the menu"
    private let noWords = "No words recognised"

    @Test func aMessageShowsAtOnceAndTheBaseReturnsWhenItEnds() {
        var plan = PillPlan(base: "hidden")
        #expect(plan.setBase("processing", interrupts: false, at: 0) == .base("processing"))
        #expect(plan.raise(short, at: 0) == .message(short))
        let end = NoticeLayout.duration(for: short)
        #expect(plan.nextDeadline == end)
        #expect(plan.tick(at: end - 0.01) == nil)
        #expect(plan.tick(at: end) == .base("processing"))
        #expect(plan.nextDeadline == nil)
    }

    @Test func aBaseSetUnderAMessageWaitsForIt() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(short, at: 0)
        #expect(plan.setBase("loading model", interrupts: false, at: 0.1) == nil)
        #expect(plan.tick(at: NoticeLayout.duration(for: short)) == .base("loading model"))
    }

    @Test func theNewestRoutineMessageReplacesTheOneOnScreen() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(long, at: 0)
        #expect(plan.raise(short, at: 0.1) == .message(short))
        #expect(plan.nextDeadline == 0.1 + NoticeLayout.duration(for: short))
    }

    @Test func anImportantMessageUnderItsMinimumReadDropsANewerRoutineOne() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        #expect(plan.raise(short, at: 1) == nil)
        #expect(plan.nextDeadline == NoticeLayout.duration(for: lost))
        #expect(plan.tick(at: NoticeLayout.duration(for: lost)) == .base("hidden"))
    }

    /// The same message is queued once, even when raised again.
    @Test func anImportantMessageUnderItsMinimumReadQueuesANewerImportantOneOnce() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        #expect(plan.raise(long, at: 1, important: true) == nil)
        #expect(plan.raise(long, at: 1.5, important: true) == nil)
        #expect(plan.raise(lost, at: 2, important: true) == nil)
        let readUntil = NoticeLayout.minimumRead(for: lost)
        #expect(plan.nextDeadline == readUntil)
        #expect(plan.tick(at: readUntil) == .message(long))
        #expect(plan.nextDeadline == readUntil + NoticeLayout.duration(for: long))
    }

    @Test func anImportantMessageReadForItsMinimumTimeGivesWayToANewerOne() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        #expect(plan.raise(short, at: NoticeLayout.minimumRead(for: lost)) == .message(short))
    }

    /// A routine message is about the attempt before the recording: it must not show after it.
    @Test func theBarsReplaceAMessageAtOnceAndARoutineOneDoesNotReturn() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(short, at: 0)
        #expect(plan.setBase("listening", interrupts: true, at: 0.2) == .base("listening"))
        #expect(plan.nextDeadline == nil)
        #expect(plan.tick(at: 100) == nil)
        #expect(plan.setBase("processing", interrupts: false, at: 5) == .base("processing"))
    }

    @Test func anImportantMessageCutByTheBarsShowsFirstOnceTheyEnd() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(short, at: 0)
        _ = plan.raise(lost, at: 0.5, important: true)
        _ = plan.raise(long, at: 1, important: true)
        _ = plan.setBase("listening", interrupts: true, at: 1.5)
        #expect(plan.setBase("processing", interrupts: false, at: 10) == .message(lost))
        #expect(plan.tick(at: 10 + NoticeLayout.minimumRead(for: lost)) == .message(long))
    }

    @Test func anImportantMessageReadForItsMinimumTimeDoesNotReturnAfterTheBars() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        _ = plan.setBase("listening", interrupts: true, at: NoticeLayout.minimumRead(for: lost))
        #expect(plan.setBase("hidden", interrupts: false, at: 10) == .base("hidden"))
    }

    /// Hands-free listening follows the hold's listening bars within one recording.
    @Test func underTheBarsImportantMessagesQueueInOrderAndRoutineOnesAreDropped() {
        var plan = PillPlan(base: "hidden")
        _ = plan.setBase("listening", interrupts: true, at: 0)
        #expect(plan.raise(lost, at: 1, important: true) == nil)
        #expect(plan.raise(noWords, at: 1.5) == nil)
        _ = plan.setBase("hands-free", interrupts: true, at: 2)
        #expect(plan.raise(long, at: 3, important: true) == nil)
        #expect(plan.raise(lost, at: 4, important: true) == nil)
        #expect(plan.setBase("processing", interrupts: false, at: 5) == .message(lost))
        #expect(plan.tick(at: 5 + NoticeLayout.minimumRead(for: lost)) == .message(long))
        let end = 5 + NoticeLayout.minimumRead(for: lost) + NoticeLayout.duration(for: long)
        #expect(plan.tick(at: end) == .base("processing"))
    }

    @Test func theSameMessageCutAndRaisedUnderTheBarsShowsOnce() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        _ = plan.setBase("listening", interrupts: true, at: 1)
        #expect(plan.raise(lost, at: 2, important: true) == nil)
        #expect(plan.setBase("processing", interrupts: false, at: 4) == .message(lost))
        #expect(plan.nextDeadline == 4 + NoticeLayout.duration(for: lost))
    }

    /// The steps of a paste that ends a hold: the processing pill goes, then the held one's notice.
    @Test func aHeldNoticeIsWithdrawnWhenTheNextDictationIsPasted() {
        let heldNotice = "You switched apps: press Ctrl+Cmd+V to paste the dictation"
        let replaced = "The earlier held dictation is in Recent"
        var plan = PillPlan(base: "hidden")
        #expect(plan.raise(heldNotice, at: 0, important: true, tag: .held) == .message(heldNotice))
        _ = plan.setBase("listening", interrupts: true, at: 1)
        #expect(plan.setBase("processing", interrupts: false, at: 5) == .message(heldNotice))
        #expect(plan.setBase("hidden", interrupts: false, at: 5.1) == nil)
        #expect(plan.withdraw(.held, at: 5.1) == .base("hidden"))
        #expect(plan.raise(replaced, at: 5.1, important: true) == .message(replaced))
        #expect(plan.nextDeadline == 5.1 + NoticeLayout.duration(for: replaced))
        #expect(plan.tick(at: 5.1 + NoticeLayout.duration(for: replaced)) == .base("hidden"))
        #expect(plan.nextDeadline == nil)
    }

    @Test func aWithdrawnCopiedMessageNeverShows() {
        let copied = "Copied for 30 s: press Cmd+V"
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        #expect(plan.raise(copied, at: 0.5, important: true, tag: .copied) == nil)
        #expect(plan.withdraw(.copied, at: 1) == nil)
        #expect(plan.nextDeadline == NoticeLayout.duration(for: lost))
        #expect(plan.tick(at: NoticeLayout.minimumRead(for: lost)) == nil)
        #expect(plan.tick(at: NoticeLayout.duration(for: lost)) == .base("hidden"))
    }

    @Test func withdrawingTheShownMessageShowsTheNextWaitingOne() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true, tag: .held)
        _ = plan.raise(long, at: 1, important: true)
        #expect(plan.withdraw(.held, at: 2) == .message(long))
        #expect(plan.nextDeadline == 2 + NoticeLayout.duration(for: long))
    }

    @Test func withdrawLeavesUntaggedAndOtherTaggedMessages() {
        var plan = PillPlan(base: "hidden")
        _ = plan.raise(lost, at: 0, important: true)
        _ = plan.raise(long, at: 0.5, important: true, tag: .copied)
        #expect(plan.withdraw(.held, at: 1) == nil)
        #expect(plan.tick(at: NoticeLayout.minimumRead(for: lost)) == .message(long))
        #expect(plan.withdraw(.held, at: 4) == nil)
    }

    /// A held notice raised under the bars is not shown once its dictation is gone.
    @Test func aWithdrawnMessageWaitingUnderTheBarsNeverShows() {
        var plan = PillPlan(base: "hidden")
        _ = plan.setBase("listening", interrupts: true, at: 0)
        #expect(plan.raise(lost, at: 1, important: true, tag: .held) == nil)
        #expect(plan.withdraw(.held, at: 2) == nil)
        #expect(plan.setBase("processing", interrupts: false, at: 5) == .base("processing"))
    }

    @Test(arguments: [0, 10, 81, 200])
    func theMinimumReadTimeIsAtMostThreeSecondsAndNeverLongerThanTheMessage(characters: Int) {
        let message = String(repeating: "a", count: characters)
        #expect(NoticeLayout.minimumRead(for: message) == min(NoticeLayout.duration(for: message), 3))
    }
}
