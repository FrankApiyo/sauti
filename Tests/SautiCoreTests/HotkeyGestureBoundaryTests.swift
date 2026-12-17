import Testing
@testable import SautiCore

/// Times and limits are exact binary fractions, so each boundary is decided by the comparison, not by rounding.
@Suite struct HotkeyGestureBoundaryTests {
    private func machine() -> HotkeyGesture {
        HotkeyGesture(config: GestureConfig(tapMax: 0.25, doubleTapWindow: 0.5, chordCancelWindow: 1.0, maxDuration: 60))
    }

    @Test func aReleaseExactlyAtTheTapLimitIsAHold() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.triggerUp(at: 0.25)).actions == [.stopAndTranscribe])
    }

    @Test func aSecondPressExactlyAtTheEndOfTheWindowLocksHandsFree() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.125))
        #expect(g.handle(.triggerDown(at: 0.625)).actions == [.enterHandsFree])
    }

    @Test func aTickExactlyAtTheEndOfTheWindowKeepsTheTap() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.125))
        #expect(g.handle(.tick(at: 0.625)).actions == [])
        #expect(g.handle(.tick(at: 0.75)).actions == [.cancel])
    }

    @Test func anotherKeyExactlyAtTheChordLimitIsIgnored() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        #expect(g.handle(.otherKeyDown(isSpace: false, at: 1.0)).actions == [])
        #expect(g.handle(.triggerUp(at: 2)).actions == [.stopAndTranscribe])
    }

    @Test(arguments: [false, true])
    func aTickExactlyAtTheTimeLimitKeepsRecording(handsFree: Bool) {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        if handsFree { _ = g.handle(.otherKeyDown(isSpace: true, at: 0.5)) }
        #expect(g.handle(.tick(at: 60)).actions == [])
        #expect(g.handle(.tick(at: 60.5)).actions == [.stopAtTimeLimit])
    }

    /// The second press lands after the window but before the tick that would close it.
    @Test func aLateSecondPressBeforeTheTickStartsANewHold() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.125))
        #expect(g.handle(.triggerDown(at: 0.75)).actions == [.cancel, .startRecording])
        #expect(g.isHolding)
        #expect(g.handle(.triggerUp(at: 2)).actions == [.stopAndTranscribe])
        #expect(g.isIdle)
    }

    @Test func escapeDuringTheTapWindowIsSwallowed() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.125))
        #expect(g.handle(.escape(at: 0.25)) == GestureOutput(actions: [.cancel], swallow: true))
    }

    @Test func escapeInHandsFreeAfterTheReleaseIsSwallowed() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.otherKeyDown(isSpace: true, at: 0.5))
        _ = g.handle(.triggerUp(at: 0.75))
        #expect(g.handle(.escape(at: 4)) == GestureOutput(actions: [.cancel], swallow: true))
    }

    @Test func spaceDuringTheTapWindowCancelsAndReachesTheApp() {
        var g = machine()
        _ = g.handle(.triggerDown(at: 0))
        _ = g.handle(.triggerUp(at: 0.125))
        #expect(g.handle(.otherKeyDown(isSpace: true, at: 0.25)) == GestureOutput(actions: [.cancel], swallow: false))
    }
}
