import Testing
@testable import SautiCore

@Suite struct HotkeyGestureTests {
    private func machine() -> HotkeyGesture {
        HotkeyGesture(config: GestureConfig(tapMax: 0.25, doubleTapWindow: 0.35, chordCancelWindow: 1.0, maxDuration: 60))
    }

    @Test func holdThenReleaseTranscribes() {
        var g = machine()
        #expect(g.handle(.triggerDown(at: 0)).actions == [.startRecording])
        #expect(g.handle(.triggerUp(at: 2)).actions == [.stopAndTranscribe])
        #expect(g.isIdle)
    }

    @Test func recordingStartsOnPressNotRelease() {
        var g = machine()
        let out = g.handle(.triggerDown(at: 0))
        #expect(out.actions == [.startRecording])
        #expect(!g.isIdle)
    }

    @Test func lonelyQuickTapIsDiscardedAfterWindow() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.triggerUp(at: 0.1)).actions == [])
        #expect(g.handle(.tick(at: 0.3)).actions == [])
        #expect(g.handle(.tick(at: 0.5)).actions == [.cancel])
        #expect(g.isIdle)
    }

    @Test func doubleTapLocksHandsFreeAndNextTapStops() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.1))
        #expect(g.handle(.triggerDown(at: 0.3)).actions == [.enterHandsFree])
        #expect(g.handle(.triggerUp(at: 0.4)).actions == [])
        #expect(g.handle(.tick(at: 5)).actions == [])
        #expect(g.handle(.triggerDown(at: 10)).actions == [.stopAndTranscribe])
        #expect(g.handle(.triggerUp(at: 10.1)).actions == [])
        #expect(g.isIdle)
    }

    @Test func secondTapTooLateStartsFreshRecording() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.1))
        #expect(g.handle(.tick(at: 0.6)).actions == [.cancel])
        #expect(g.handle(.triggerDown(at: 0.7)).actions == [.startRecording])
    }

    @Test func spaceWhileHoldingLocksHandsFreeAndIsSwallowed() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        let out = g.handle(.otherKeyDown(isSpace: true, at: 0.5))
        #expect(out.actions == [.enterHandsFree])
        #expect(out.swallow)
        #expect(g.handle(.triggerUp(at: 0.6)).actions == [])
        #expect(g.handle(.triggerDown(at: 3)).actions == [.stopAndTranscribe])
    }

    @Test func escapeCancelsAndIsSwallowedOnlyWhileRecording() {
        var g = machine()
        #expect(!g.handle(.escape(at: 0)).swallow)
        _ = g.handle(.triggerDown(at: 1))
        let out = g.handle(.escape(at: 2))
        #expect(out.actions == [.cancel])
        #expect(out.swallow)
        #expect(g.handle(.triggerUp(at: 2.5)).actions == [])
        #expect(g.isIdle)
    }

    @Test func escapeCancelsHandsFree() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.otherKeyDown(isSpace: true, at: 0.5))
        _ = g.handle(.triggerUp(at: 0.6))
        #expect(g.handle(.escape(at: 4)).actions == [.cancel])
        #expect(g.isIdle)
    }

    @Test func otherKeySoonAfterPressMeansChordAndCancels() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        let out = g.handle(.otherKeyDown(isSpace: false, at: 0.2))
        #expect(out.actions == [.cancel])
        #expect(!out.swallow)
        #expect(g.handle(.triggerUp(at: 0.4)).actions == [])
        #expect(g.isIdle)
    }

    @Test func otherKeyLateInLongHoldIsIgnored() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.otherKeyDown(isSpace: false, at: 5)).actions == [])
        #expect(g.handle(.triggerUp(at: 8)).actions == [.stopAndTranscribe])
    }

    @Test func otherKeyDuringTapWindowCancels() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.1))
        #expect(g.handle(.otherKeyDown(isSpace: false, at: 0.2)).actions == [.cancel])
        #expect(g.isIdle)
    }

    @Test func spaceIsAnOrdinaryChordWhenItDoesNotLockHandsFree() {
        var g = HotkeyGesture(config: GestureConfig(spaceLocksHandsFree: false))
        _ = g.handle(.triggerDown(at: 0))
        let space = g.handle(.otherKeyDown(isSpace: true, at: 0.5))
        #expect(space == GestureOutput(actions: [.cancel], swallow: false))
        #expect(g.isIdle)
    }

    @Test func aDoubleTapLocksHandsFreeWhenSpaceDoesNot() {
        var g = HotkeyGesture(config: GestureConfig(spaceLocksHandsFree: false))
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.1))
        #expect(g.handle(.triggerDown(at: 0.3)).actions == [.enterHandsFree])
    }

    @Test func maxDurationStopsHoldAndHandsFree() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.tick(at: 61)).actions == [.stopAtTimeLimit])
        #expect(g.handle(.triggerUp(at: 62)).actions == [])
        #expect(g.isIdle)

        _ = g.handle(.triggerDown(at: 100))
        _ = g.handle(.otherKeyDown(isSpace: true, at: 100.5))
        _ = g.handle(.triggerUp(at: 101))
        #expect(g.handle(.tick(at: 161)).actions == [.stopAtTimeLimit])
        #expect(g.isIdle)
    }

    @Test func repeatedTriggerDownWhileHeldIsIgnored() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.triggerDown(at: 0.5)).actions == [])
        #expect(g.handle(.triggerUp(at: 1)).actions == [.stopAndTranscribe])
    }

    @Test func isHoldingOnlyWhileTheTriggerIsHeldForPushToTalk() {
        var g = machine()
        #expect(!g.isHolding)
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.isHolding)
        _ = g.handle(.otherKeyDown(isSpace: true, at: 0.5))
        #expect(!g.isHolding)
        #expect(!g.isIdle)
    }

    /// Escape, a chord or the time limit while the trigger is held, and a stop tap in hands-free,
    /// all end the take with the trigger still down. The machine is idle at once, its release does nothing,
    /// and the next press starts a new take.
    @Test(arguments: [
        [GestureEvent.triggerDown(at: 0), .escape(at: 0.5)],
        [.triggerDown(at: 0), .otherKeyDown(isSpace: false, at: 0.5)],
        [.triggerDown(at: 0), .otherKeyDown(isSpace: true, at: 0.5), .triggerUp(at: 0.6), .triggerDown(at: 3)],
        [.triggerDown(at: 0), .tick(at: 61)],
        [.triggerDown(at: 0), .otherKeyDown(isSpace: true, at: 0.5), .escape(at: 1)],
        [.triggerDown(at: 0), .otherKeyDown(isSpace: true, at: 0.5), .tick(at: 61)],
    ])
    func endingATakeWhileTheTriggerIsDownIsIdleAtOnce(events: [GestureEvent]) {
        var g = machine()
        let actions = events.flatMap { g.handle($0).actions }
        #expect([.cancel, .stopAndTranscribe, .stopAtTimeLimit].contains(actions.last))
        #expect(g.isIdle)
        #expect(g.handle(.triggerUp(at: 70)).actions == [])
        #expect(g.handle(.triggerDown(at: 71)).actions == [.startRecording])
    }

    @Test func isBusyFromThePressUntilTheTakeEnds() {
        var g = machine()
        #expect(g.isIdle)
        _ = g.handle(.triggerDown(at: 0))
        #expect(!g.isIdle)
        _ = g.handle(.triggerUp(at: 0.1))
        #expect(!g.isIdle)
        _ = g.handle(.triggerDown(at: 0.3))
        #expect(!g.isIdle)
        _ = g.handle(.escape(at: 1))
        #expect(g.isIdle)
    }

    @Test func resetReturnsToIdle() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        g.reset()
        #expect(g.isIdle)
        #expect(g.handle(.triggerUp(at: 1)).actions == [])
    }
}
