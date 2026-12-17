import Testing
@testable import SautiCore

@Suite struct EventTimeTests {
    @Test func anEventIsHandledAtItsOwnTimeNotWhenItIsRead() {
        #expect(EventTime.seconds(stamped: 10.10, now: 10.32) == 10.10)
    }

    @Test(arguments: [0.0, -1.0])
    func anUnstampedEventIsHandledNow(stamped: Double) {
        #expect(EventTime.seconds(stamped: stamped, now: 10.32) == 10.32)
    }

    @Test func aStampLaterThanNowIsNotOnThisClockSoTheEventIsHandledNow() {
        #expect(EventTime.seconds(stamped: 99, now: 10.32) == 10.32)
    }

    /// Mach ticks read as nanoseconds run about 42 times slow on Apple silicon.
    @Test func aStampFromASlowerClockIsHandledNow() {
        #expect(EventTime.seconds(stamped: 7781.18, now: 324215.78) == 324215.78)
    }

    @Test func aStampUpToTheLagBoundIsTrustedAndOneBeyondItIsNot() {
        let now = 100.0
        #expect(EventTime.seconds(stamped: now - EventTime.maxLag, now: now) == now - EventTime.maxLag)
        #expect(EventTime.seconds(stamped: now - EventTime.maxLag - 0.01, now: now) == now)
    }

    /// The release of a 0.1 s tap is read 0.22 s late because the main thread was busy.
    @Test func aQuickTapReadLateStaysATap() {
        var g = HotkeyGesture(config: GestureConfig(tapMax: 0.25, doubleTapWindow: 0.35))
        let reads: [(stamped: Double, readAt: Double, up: Bool)] = [
            (0.00, 0.00, false),
            (0.10, 0.32, true),
        ]
        let actions = reads.flatMap { read -> [GestureAction] in
            let t = EventTime.seconds(stamped: read.stamped, now: read.readAt)
            return g.handle(read.up ? .triggerUp(at: t) : .triggerDown(at: t)).actions
        }
        #expect(actions == [.startRecording])
        #expect(!g.isIdle)
    }

    /// A 0.4 s hold whose press is read 0.38 s late, while the previous transcript is pasted.
    @Test func aHoldWhosePressIsReadLateStaysAHold() {
        var g = HotkeyGesture(config: GestureConfig(tapMax: 0.25, doubleTapWindow: 0.35))
        let down = EventTime.seconds(stamped: 0.03, now: 0.41)
        let up = EventTime.seconds(stamped: 0.43, now: 0.43)
        #expect(g.handle(.triggerDown(at: down)).actions == [.startRecording])
        #expect(g.handle(.triggerUp(at: up)).actions == [.stopAndTranscribe])
    }
}
