import CoreGraphics
import Testing
@testable import SautiCore

@Suite struct KeyRouterTests {
    private static let vKey: Int64 = 9, aKey: Int64 = 0, dvorakV: Int64 = 47
    private static let controlCommand: CGEventFlags = [.maskControl, .maskCommand]

    private func recording() -> KeyRouter {
        var router = KeyRouter(trigger: .fn)
        let start = router.flagsChanged(keyCode: 63, flags: .maskSecondaryFn, at: 0)
        #expect(start.actions == [.startRecording])
        #expect(router.gesture.isHolding)
        return router
    }

    @Test func pasteLastHeldWhileRecordingFiresOnceAndNeverReachesTheGesture() {
        var router = recording()
        let press = router.keyDown(Self.vKey, flags: Self.controlCommand, isRepeat: false, at: 0.5, vKeyCode: Self.vKey)
        let repeats = (0..<2).map { i in
            router.keyDown(Self.vKey, flags: Self.controlCommand, isRepeat: true, at: 1 + Double(i),
                           vKeyCode: Self.vKey)
        }
        let release = router.keyUp(Self.vKey)
        #expect(press == KeyRoute(swallow: true, pasteLast: true))
        #expect(repeats == [KeyRoute(swallow: true), KeyRoute(swallow: true)])
        #expect(release == KeyRoute(swallow: true))
        #expect(router.gesture.isHolding)
    }

    /// On Dvorak the key that types "v" is another key; V's position with Control+Command is an ordinary chord.
    @Test func controlCommandOnAnotherKeyIsAChordThatCancels() {
        var router = recording()
        let press = router.keyDown(Self.vKey, flags: Self.controlCommand, isRepeat: false, at: 0.5,
                                   vKeyCode: Self.dvorakV)
        #expect(press == KeyRoute(actions: [.cancel], reachesApp: true))
        #expect(router.gesture.isIdle)
    }

    /// The old key's release is no longer seen, so its press would keep the take open.
    @Test func aTriggerChangeForgetsTheOldKeysPress() {
        var router = recording()
        router.trigger = .rightOption
        #expect(router.gesture.isIdle)
        let press = router.flagsChanged(keyCode: TriggerKey.rightOption.keyCode, flags: CGEventFlags(rawValue: 0x40),
                                        at: 1)
        #expect(press.actions == [.startRecording])
    }

    @Test func settingTheSameTriggerKeepsThePress() {
        var router = recording()
        router.trigger = .fn
        #expect(router.gesture.isHolding)
        let release = router.flagsChanged(keyCode: TriggerKey.fn.keyCode, flags: [], at: 1)
        #expect(release.actions == [.stopAndTranscribe])
    }

    @Test func pasteLastWhileIdleIsTakenFromTheApp() {
        var router = KeyRouter()
        let press = router.keyDown(Self.vKey, flags: Self.controlCommand, isRepeat: false, at: 0, vKeyCode: Self.vKey)
        #expect(press == KeyRoute(swallow: true, pasteLast: true))
    }

    /// A repeat whose press the tap did not take, as when the keys were held before the tap started.
    @Test func aPasteLastRepeatWithoutItsPressIsTakenButDoesNotPaste() {
        var router = KeyRouter()
        let repeated = router.keyDown(Self.vKey, flags: Self.controlCommand, isRepeat: true, at: 0, vKeyCode: Self.vKey)
        #expect(repeated == KeyRoute(swallow: true))
    }

    @Test func typingWhileIdleReachesTheAppAndNothingElse() {
        var router = KeyRouter()
        let routes = [GestureKey.escape, GestureKey.space, Self.aKey].map {
            router.keyDown($0, flags: [], isRepeat: false, at: 0, vKeyCode: Self.vKey)
        }
        #expect(routes == Array(repeating: KeyRoute(reachesApp: true), count: 3))
    }

    @Test func spaceWhileHoldingLocksHandsFreeAndStaysFromTheApp() {
        var router = recording()
        let space = router.keyDown(GestureKey.space, flags: [], isRepeat: false, at: 0.1, vKeyCode: Self.vKey)
        #expect(space == KeyRoute(swallow: true, actions: [.enterHandsFree]))
    }

    @Test(arguments: [TriggerKey.rightCommand, .rightOption])
    func spaceWhileHoldingAModifierTriggerIsAShortcutThatReachesTheApp(trigger: TriggerKey) {
        var router = KeyRouter(trigger: trigger)
        let flags = CGEventFlags(rawValue: 0x10 | 0x40)
        #expect(router.flagsChanged(keyCode: trigger.keyCode, flags: flags, at: 0).actions == [.startRecording])
        let space = router.keyDown(GestureKey.space, flags: flags, isRepeat: false, at: 0.1, vKeyCode: Self.vKey)
        #expect(space == KeyRoute(actions: [.cancel], reachesApp: true))
    }

    @Test func changingTheTriggerChangesWhatSpaceDoes() {
        var router = KeyRouter(trigger: .rightOption)
        router.trigger = .fn
        _ = router.flagsChanged(keyCode: 63, flags: .maskSecondaryFn, at: 0)
        let space = router.keyDown(GestureKey.space, flags: [], isRepeat: false, at: 0.1, vKeyCode: Self.vKey)
        #expect(space == KeyRoute(swallow: true, actions: [.enterHandsFree]))
        router.trigger = .rightCommand
        #expect(!router.gesture.config.spaceLocksHandsFree)
        #expect(router.gesture.isIdle)
    }

    @Test(arguments: [
        (TriggerKey.fn, Int64(63), CGEventFlags.maskSecondaryFn),
        (.rightOption, 61, CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x40)),
        (.rightCommand, 54, CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x10)),
    ])
    func eachTriggerStartsOnItsOwnKeyAndFlag(trigger: TriggerKey, code: Int64, flags: CGEventFlags) {
        var router = KeyRouter(trigger: trigger)
        #expect(trigger.keyCode == code)
        #expect(router.flagsChanged(keyCode: code, flags: flags, at: 0).actions == [.startRecording])
        #expect(router.flagsChanged(keyCode: code, flags: flags, at: 0.1).actions == [])
        #expect(router.flagsChanged(keyCode: code, flags: [], at: 1).actions == [.stopAndTranscribe])
    }

    /// The left-hand twins share the modifier flag but not the device bit or the key code.
    @Test(arguments: [
        (TriggerKey.rightOption, Int64(58), CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x20)),
        (.rightOption, 61, CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x20)),
        (.rightCommand, 55, CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08)),
        (.rightCommand, 54, CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x08)),
        (.fn, 61, CGEventFlags.maskSecondaryFn),
    ])
    func anotherKeyOrTheLeftTwinStartsNothing(trigger: TriggerKey, code: Int64, flags: CGEventFlags) {
        var router = KeyRouter(trigger: trigger)
        #expect(router.flagsChanged(keyCode: code, flags: flags, at: 0) == KeyRoute())
        #expect(router.gesture.isIdle)
    }

    @Test func aReleaseMissedWhileTheTapWasOffIsFoundByResync() {
        var router = recording()
        #expect(router.resync(flags: .maskSecondaryFn, at: 1) == [])
        #expect(router.resync(flags: [], at: 1) == [.stopAndTranscribe])
        #expect(router.resync(flags: [], at: 2) == [])
        #expect(router.flagsChanged(keyCode: 63, flags: .maskSecondaryFn, at: 3).actions == [.startRecording])
    }

    @Test func aTapThenTheDoubleTapWindowCancelsOnTheTick() {
        var router = recording()
        _ = router.flagsChanged(keyCode: 63, flags: [], at: 0.1)
        #expect(router.tick(at: 0.3) == [])
        #expect(router.tick(at: 0.5) == [.cancel])
    }

    @Test func resetLeavesTheGestureIdle() {
        var router = recording()
        router.resetGesture()
        #expect(router.gesture.isIdle)
    }

    @Test func aHeldKeyReleasedWhileTheTapWasOffIsForgotten() {
        var router = recording()
        _ = router.keyDown(GestureKey.space, flags: [], isRepeat: false, at: 0.1, vKeyCode: Self.vKey)
        router.forgetReleased { _ in false }
        #expect(router.keyUp(GestureKey.space) == KeyRoute())
    }
}

@Suite struct EventTimeNanosecondsTests {
    /// NSEvent reads a CGEvent's timestamp as nanoseconds since boot; the tap does the same off the main thread.
    @Test func aStampInNanosecondsIsReadAsSeconds() {
        #expect(EventTime.seconds(nanoseconds: 1_500_000_000, now: 2) == 1.5)
        #expect(EventTime.seconds(nanoseconds: 0, now: 2) == 2)
    }
}
