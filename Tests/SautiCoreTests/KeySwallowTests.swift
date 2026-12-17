import Testing
@testable import SautiCore

@Suite struct KeySwallowTests {
    private static let space: Int64 = 49, escape: Int64 = 53, vKey: Int64 = 9, aKey: Int64 = 0

    private enum Key {
        /// `taken` is what the gesture or the paste-last shortcut would answer for this press.
        case down(Int64, taken: Bool)
        case autorepeat(Int64, taken: Bool)
        case up(Int64)
    }

    /// Whether each event is kept from the focused app.
    private func swallowed(_ events: [Key]) -> [Bool] {
        var keys = KeySwallow()
        return events.map { event in
            switch event {
            case .down(let code, let taken): keys.keyDown(code, isRepeat: false, taken: { taken })
            case .autorepeat(let code, let taken): keys.keyDown(code, isRepeat: true, taken: { taken })
            case .up(let code): keys.keyUp(code)
            }
        }
    }

    /// Space (hands-free chord), Escape (cancel) and V (paste last) are the keys Sauti takes.
    @Test(arguments: [space, escape, vKey])
    func aTakenKeyKeepsItsRepeatsAndItsReleaseFromTheApp(code: Int64) {
        let events: [Key] = [
            .down(code, taken: true), .autorepeat(code, taken: false), .autorepeat(code, taken: false), .up(code),
        ]
        #expect(swallowed(events) == [true, true, true, true])
    }

    @Test func theRepeatOfATakenKeyIsNotShownToTheGestureAgain() {
        var keys = KeySwallow()
        var asked = 0
        let first = keys.keyDown(Self.escape, isRepeat: false) {
            asked += 1
            return true
        }
        let repeated = keys.keyDown(Self.escape, isRepeat: true) {
            asked += 1
            return false
        }
        #expect(first && repeated)
        #expect(asked == 1)
    }

    @Test func aKeyThatWasNotTakenReachesTheAppWithItsRepeatsAndRelease() {
        let space = Self.space
        let events: [Key] = [.down(space, taken: false), .autorepeat(space, taken: false), .up(space)]
        #expect(swallowed(events) == [false, false, false])
    }

    @Test func anotherKeyIsNotSwallowedWhileATakenKeyIsHeld() {
        let (space, a) = (Self.space, Self.aKey)
        let events: [Key] = [
            .down(space, taken: true), .down(a, taken: false), .autorepeat(a, taken: false), .up(a), .up(space),
        ]
        #expect(swallowed(events) == [true, false, false, false, true])
    }

    @Test func twoTakenKeysHeldTogetherAreBothSwallowedUntilReleased() {
        let (space, escape) = (Self.space, Self.escape)
        let events: [Key] = [
            .down(space, taken: true), .down(escape, taken: true), .autorepeat(space, taken: false),
            .up(escape), .up(space),
        ]
        #expect(swallowed(events) == [true, true, true, true, true])
    }

    @Test func theReleaseIsSwallowedOnceThenTheNextPressIsDecidedAgain() {
        let escape = Self.escape
        let events: [Key] = [
            .down(escape, taken: true), .up(escape), .up(escape), .down(escape, taken: false), .up(escape),
        ]
        #expect(swallowed(events) == [true, true, false, false, false])
    }

    /// The release can be lost while the tap is switched off; the next real press must not stay swallowed.
    @Test func aNewPressOfAKeyWhoseReleaseWasMissedIsDecidedAgain() {
        let space = Self.space
        let events: [Key] = [
            .down(space, taken: true), .down(space, taken: false), .autorepeat(space, taken: false), .up(space),
        ]
        #expect(swallowed(events) == [true, false, false, false])
    }

    /// V held, then Control and Command added: the app saw the V press, so it must also see the release.
    @Test func aRepeatThatIsTakenLeavesTheReleaseToTheApp() {
        let vKey = Self.vKey
        let events: [Key] = [
            .down(vKey, taken: false), .autorepeat(vKey, taken: true), .autorepeat(vKey, taken: false), .up(vKey),
        ]
        #expect(swallowed(events) == [false, true, false, false])
    }

    /// The tap was off while Space, taken for the hands-free chord, stayed down.
    @Test func aTakenKeyStillDownKeepsItsRepeatsAndReleaseFromTheApp() {
        var keys = KeySwallow()
        let pressed = keys.keyDown(Self.space, isRepeat: false, taken: { true })
        keys.forgetReleased { $0 == Self.space }
        let repeated = keys.keyDown(Self.space, isRepeat: true, taken: { false })
        let released = keys.keyUp(Self.space)
        #expect([pressed, repeated, released] == [true, true, true])
    }

    /// A key whose release was missed while the tap was off, pressed again before the tap came back.
    @Test func aTakenKeyReleasedWhileTheTapWasOffIsForgotten() {
        var keys = KeySwallow()
        let pressed = keys.keyDown(Self.space, isRepeat: false, taken: { true })
        keys.forgetReleased { _ in false }
        let repeated = keys.keyDown(Self.space, isRepeat: true, taken: { false })
        let released = keys.keyUp(Self.space)
        #expect([pressed, repeated, released] == [true, false, false])
    }
}

/// The keys as the event tap's router sees them, decided by the real gesture.
@Suite struct KeySwallowGestureTests {
    private struct Tap {
        var router = KeyRouter(trigger: .fn, config: GestureConfig(tapMax: 0.25, doubleTapWindow: 0.35))
        var gesture: HotkeyGesture { router.gesture }

        mutating func trigger(down: Bool, at t: Double) {
            _ = router.flagsChanged(keyCode: TriggerKey.fn.keyCode, flags: down ? .maskSecondaryFn : [], at: t)
        }

        mutating func keyDown(_ code: Int64, isRepeat: Bool = false, at t: Double) -> Bool {
            router.keyDown(code, flags: [], isRepeat: isRepeat, at: t, vKeyCode: 9).swallow
        }

        mutating func keyUp(_ code: Int64) -> Bool { router.keyUp(code).swallow }
    }

    @Test func spaceHeldPastTheRepeatDelayWhileEnteringHandsFreeTypesNothing() {
        var tap = Tap()
        tap.trigger(down: true, at: 0)
        let space = GestureKey.space
        let swallowed = [
            tap.keyDown(space, at: 0.1),
            tap.keyDown(space, isRepeat: true, at: 0.6),
            tap.keyDown(space, isRepeat: true, at: 0.7),
            tap.keyUp(space),
        ]
        #expect(swallowed == [true, true, true, true])
        #expect(!tap.gesture.isIdle)
    }

    @Test(arguments: [false, true])
    func escapeHeldPastTheRepeatDelayAfterCancellingReachesNothing(handsFree: Bool) {
        var tap = Tap()
        tap.trigger(down: true, at: 0)
        if handsFree {
            let chord = [tap.keyDown(GestureKey.space, at: 0.1), tap.keyUp(GestureKey.space)]
            #expect(chord == [true, true])
            tap.trigger(down: false, at: 0.2)
        }
        #expect(!tap.gesture.isIdle)
        let escape = GestureKey.escape
        let swallowed = [
            tap.keyDown(escape, at: 1),
            tap.keyDown(escape, isRepeat: true, at: 1.5),
            tap.keyDown(escape, isRepeat: true, at: 1.6),
            tap.keyUp(escape),
        ]
        #expect(swallowed == [true, true, true, true])
        #expect(tap.gesture.isIdle)
    }

    @Test func escapeHeldFromBeforeARecordingDoesNotCancelItAndKeepsItsRelease() {
        var tap = Tap()
        let escape = GestureKey.escape
        let beforeRecording = [tap.keyDown(escape, at: 0), tap.keyDown(escape, isRepeat: true, at: 0.5)]
        tap.trigger(down: true, at: 0.6)
        let whileRecording = [tap.keyDown(escape, isRepeat: true, at: 0.7), tap.keyUp(escape)]
        #expect(beforeRecording == [false, false])
        #expect(whileRecording == [false, false])
        #expect(!tap.gesture.isIdle)
    }

    @Test func typingWhileIdleReachesTheApp() {
        var tap = Tap()
        let space = GestureKey.space
        let escape = GestureKey.escape
        let swallowed = [
            tap.keyDown(space, at: 0), tap.keyDown(space, isRepeat: true, at: 0.5), tap.keyUp(space),
            tap.keyDown(escape, at: 1), tap.keyDown(escape, isRepeat: true, at: 1.5), tap.keyUp(escape),
        ]
        #expect(swallowed == [false, false, false, false, false, false])
    }
}

@Suite struct GestureKeyTests {
    @Test func aFreshPressMapsToItsGestureEvent() {
        #expect(GestureKey.event(forKeyCode: GestureKey.escape, isRepeat: false, at: 1) == .escape(at: 1))
        let space = GestureKey.event(forKeyCode: GestureKey.space, isRepeat: false, at: 1)
        #expect(space == .otherKeyDown(isSpace: true, at: 1))
        #expect(GestureKey.event(forKeyCode: 0, isRepeat: false, at: 1) == .otherKeyDown(isSpace: false, at: 1))
    }

    /// The app already saw the press that started the repeats, so they are not the user's cancel or chord.
    @Test(arguments: [GestureKey.escape, GestureKey.space, 0])
    func anAutorepeatIsNotAGestureEvent(code: Int64) {
        #expect(GestureKey.event(forKeyCode: code, isRepeat: true, at: 1) == nil)
    }
}
