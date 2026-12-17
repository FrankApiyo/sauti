import Testing
@testable import SautiCore

@Suite struct PressCheckTests {
    @Test func wisprFlowRunningStopsAnFnPress() {
        let refusal = PressCheck.refusal(microphone: .granted, trigger: .fn, wisprFlowRunning: true)
        #expect(refusal == .whenHeld(PressCheck.wisprFlowNotice))
    }

    @Test(arguments: [TriggerKey.rightOption, .rightCommand])
    func wisprFlowIsNotAskedAboutForAnotherTrigger(trigger: TriggerKey) {
        var asked = false
        let wispr = { asked = true; return true }
        let refusal = PressCheck.refusal(microphone: .granted, trigger: trigger, wisprFlowRunning: wispr())
        #expect(refusal == nil)
        #expect(!asked)
    }

    @Test func anFnPressWithoutWisprFlowStarts() {
        #expect(PressCheck.refusal(microphone: .granted, trigger: .fn, wisprFlowRunning: false) == nil)
    }

    @Test func theMicrophoneNoticeComesFirstAndAtThePress() {
        let refusal = PressCheck.refusal(microphone: .denied, trigger: .fn, wisprFlowRunning: true)
        let notice = MicrophoneAccess.denied.pressNotice ?? "missing"
        #expect(refusal == .now(notice))
        #expect(refusal?.notice(after: HotkeyGesture()) == notice)
    }

    private let wispr = PressRefusal.whenHeld(PressCheck.wisprFlowNotice)

    private func gesture(_ events: [GestureEvent]) -> HotkeyGesture {
        var gesture = HotkeyGesture()
        events.forEach { _ = gesture.handle($0) }
        return gesture
    }

    /// Fn+Delete and other Fn shortcuts are released or chorded within the tap time.
    @Test func aTapOrShortcutWhileWisprFlowRunsShowsNothing() {
        let tap = gesture([.triggerDown(at: 0), .triggerUp(at: 0.1)])
        let shortcut = gesture([.triggerDown(at: 0), .otherKeyDown(isSpace: false, at: 0.1)])
        #expect(wispr.notice(after: tap) == nil)
        #expect(wispr.notice(after: shortcut) == nil)
        #expect(wispr.notice(after: HotkeyGesture()) == nil)
    }

    @Test func aRealHoldWhileWisprFlowRunsSaysWhy() {
        #expect(wispr.notice(after: gesture([.triggerDown(at: 0)])) == PressCheck.wisprFlowNotice)
    }

    /// Both lock hands-free, which records nothing while Wispr Flow runs.
    @Test func aDoubleTapOrFnSpaceWhileWisprFlowRunsGetsTheReminder() {
        let doubleTap = gesture([.triggerDown(at: 0), .triggerUp(at: 0.1), .triggerDown(at: 0.2)])
        let fnSpace = gesture([.triggerDown(at: 0), .otherKeyDown(isSpace: true, at: 0.1)])
        #expect(wispr.notice(after: doubleTap) == PressCheck.wisprFlowNotice)
        #expect(wispr.notice(after: fnSpace) == PressCheck.wisprFlowNotice)
    }
}
