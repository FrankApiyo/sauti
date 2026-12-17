import Testing
@testable import SautiCore

@Suite struct DeliveryPolicyTests {
    private let notes = "com.apple.Notes", terminal = "com.apple.Terminal"

    private func facts(_ change: (inout DeliveryFacts) -> Void = { _ in }) -> DeliveryFacts {
        var facts = DeliveryFacts(appAtRelease: notes, appNow: notes)
        change(&facts)
        return facts
    }

    @Test func anOrdinaryDictationIsInserted() {
        #expect(DeliveryPolicy.decide(facts()) == .insert(secureInput: false))
    }

    /// The password field is gone when the text is ready, so nothing is pasted or saved.
    @Test(arguments: [(true, false), (false, true), (true, true)])
    func secureInputWhileSpeakingThatEndedIsHeldOutOfHistory(atStart: Bool, atRelease: Bool) {
        let delivery = DeliveryPolicy.decide(facts { $0.secureAtStart = atStart; $0.secureAtRelease = atRelease })
        #expect(delivery == .hold(.secureInput, keepInHistory: false))
    }

    @Test func secureInputStillOnUsesTheSecurePlan() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.secureAtStart = true
            $0.secureAtRelease = true
            $0.secureNow = true
        })
        #expect(delivery == .insert(secureInput: true))
    }

    @Test func secureInputOnlyNowUsesTheSecurePlan() {
        #expect(DeliveryPolicy.decide(facts { $0.secureNow = true }) == .insert(secureInput: true))
    }

    /// The lock screen gets nothing; the text waits in history.
    @Test func aLockedScreenHoldsTheTextInHistory() {
        #expect(DeliveryPolicy.decide(facts { $0.screenLocked = true; $0.secureNow = true })
            == .hold(.screenLocked, keepInHistory: true))
    }

    /// A secret does not wait behind the lock screen, also when its text is ready after the lock.
    @Test(arguments: [(true, false), (false, true)])
    func aLockedScreenDropsASecret(atStart: Bool, atRelease: Bool) {
        let delivery = DeliveryPolicy.decide(facts {
            $0.screenLocked = true
            $0.secureAtStart = atStart
            $0.secureAtRelease = atRelease
        })
        #expect(delivery == .drop)
    }

    /// A dictation that waited for the speech model is not pasted long after.
    @Test func aDictationThatWaitedPastTheLimitForTheModelIsHeld() {
        #expect(DeliveryPolicy.decide(facts { $0.modelReadyAtRelease = false; $0.waited = 20 })
            == .hold(.late, keepInHistory: true))
    }

    @Test func aDictationThatWaitedUpToTheLimitIsInserted() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.modelReadyAtRelease = false
            $0.waited = DeliveryPolicy.lateAfter
        })
        #expect(delivery == .insert(secureInput: false))
    }

    @Test func aLongTranscriptionWithTheModelReadyIsInserted() {
        #expect(DeliveryPolicy.decide(facts { $0.waited = 60 }) == .insert(secureInput: false))
    }

    /// The text was finished for the app where it was spoken.
    @Test func anotherAppInFrontHoldsTheText() {
        #expect(DeliveryPolicy.decide(facts { $0.appNow = terminal }) == .hold(.appChanged, keepInHistory: true))
        #expect(DeliveryPolicy.decide(facts { $0.appAtRelease = nil }) == .hold(.appChanged, keepInHistory: true))
    }

    @Test func noAppKnownAtEitherEndIsTheSameApp() {
        #expect(DeliveryPolicy.decide(facts { $0.appAtRelease = nil; $0.appNow = nil }) == .insert(secureInput: false))
    }

    @Test func anotherAppAfterSecureInputThatStaysOnIsHeldOutOfHistory() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.secureAtStart = true; $0.secureNow = true; $0.appNow = terminal
        })
        #expect(delivery == .hold(.appChanged, keepInHistory: false))
    }

    @Test func aSecretHeldAtQuitIsKeptOutOfHistory() {
        #expect(DeliveryPolicy.decide(facts { $0.secureAtStart = true; $0.quitting = true })
            == .hold(.quitting, keepInHistory: false))
    }

    @Test func aLateSecretIsKeptOutOfHistory() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.secureAtRelease = true
            $0.secureNow = true
            $0.modelReadyAtRelease = false
            $0.waited = 20
        })
        #expect(delivery == .hold(.late, keepInHistory: false))
    }

    @Test func quittingHoldsEveryDictation() {
        #expect(DeliveryPolicy.decide(facts { $0.quitting = true; $0.screenLocked = true; $0.appNow = terminal })
            == .hold(.quitting, keepInHistory: true))
    }

    @Test func aLockedScreenComesBeforeAnAppChange() {
        #expect(DeliveryPolicy.decide(facts { $0.screenLocked = true; $0.appNow = terminal })
            == .hold(.screenLocked, keepInHistory: true))
    }

    /// A take that ran into the time limit ended without the user, who may be elsewhere by then.
    @Test func aStopAtTheTimeLimitIsAlwaysHeld() {
        #expect(DeliveryPolicy.decide(facts { $0.stoppedAtTimeLimit = true }) == .hold(.timeLimit, keepInHistory: true))
    }

    @Test func aStopAtTheTimeLimitUnderSecureInputIsHeldOutOfHistory() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.stoppedAtTimeLimit = true
            $0.secureAtRelease = true
            $0.secureNow = true
        })
        #expect(delivery == .hold(.timeLimit, keepInHistory: false))
    }

    /// Secure input seen only at the release still keeps the text out of history.
    @Test func secureInputOnlyAtTheReleaseKeepsAHeldTextOutOfHistory() {
        let delivery = DeliveryPolicy.decide(facts {
            $0.secureAtRelease = true
            $0.secureNow = true
            $0.appNow = terminal
        })
        #expect(delivery == .hold(.appChanged, keepInHistory: false))
    }

    @Test(arguments: [HoldReason.screenLocked, .timeLimit, .appChanged, .late])
    func eachHeldDictationSaysHowToPasteIt(reason: HoldReason) {
        let notice = DeliveryPolicy.notice(for: reason, secure: false)
        #expect(notice?.contains("Ctrl+Cmd+V to paste") == true)
    }

    /// Control+Command+V only copies a secret, so the notice must not promise a paste.
    @Test(arguments: [HoldReason.secureInput, .timeLimit, .appChanged, .late])
    func aHeldSecretSaysCtrlCmdVCopiesIt(reason: HoldReason) {
        let notice = DeliveryPolicy.notice(for: reason, secure: true)
        #expect(notice?.contains("Ctrl+Cmd+V to copy") == true)
        #expect(notice?.contains("paste") == false)
    }

    @Test(arguments: [false, true])
    func aDictationHeldAtQuitSaysNothing(secure: Bool) {
        #expect(DeliveryPolicy.notice(for: .quitting, secure: secure) == nil)
    }
}
