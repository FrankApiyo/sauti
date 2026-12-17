import Testing
@testable import SautiCore

@Suite struct HeldDictationTests {
    @Test func withNothingHeldTheNewestTranscriptIsPasted() {
        var held = HeldDictation()
        #expect(held.pasted(orLast: "from history") == .init(text: "from history", secure: false))
        #expect(held.pasted(orLast: nil) == nil)
    }

    @Test func aHeldDictationIsPastedBeforeHistoryAndStays() {
        var held = HeldDictation()
        _ = held.hold("held", secure: false)
        #expect(held.pasted(orLast: "from history") == .init(text: "held", secure: false))
        #expect(held.pasted(orLast: "from history") == .init(text: "held", secure: false))
    }

    @Test func aSecureDictationIsPastedOnceAsSecureThenForgotten() {
        var held = HeldDictation()
        _ = held.hold("secret", secure: true)
        #expect(held.pasted(orLast: nil) == .init(text: "secret", secure: true))
        #expect(held.pasted(orLast: nil) == nil)
        #expect(held.isEmpty)
    }

    @Test func sleepOrTheLockScreenForgetsOnlyASecureDictation() {
        var secret = HeldDictation()
        _ = secret.hold("secret", secure: true)
        _ = secret.forgetSecure()
        #expect(secret.isEmpty)

        var plain = HeldDictation()
        _ = plain.hold("note", secure: false)
        _ = plain.forgetSecure()
        #expect(plain.pasted(orLast: nil) == .init(text: "note", secure: false))
    }

    @Test func forgetDropsAnyHeldDictation() {
        var held = HeldDictation()
        _ = held.hold("note", secure: false)
        _ = held.forget()
        #expect(held.pasted(orLast: "from history") == .init(text: "from history", secure: false))
    }

    /// The caller withdraws the dropped dictation's notice from the pill.
    @Test func everyMutatorThatDropsOrReplacesTheHeldDictationReportsIt() {
        var held = HeldDictation()
        #expect(held.hold("first", secure: false) == nil)
        #expect(held.hold("second", secure: false) != nil)
        #expect(held.forgetSecure() == false)
        #expect(held.takeWithdraws() == false)
        #expect(held.forget() == true)
        #expect(held.forget() == false)
        _ = held.hold("secret", secure: true)
        #expect(held.takeWithdraws() == true)
        _ = held.hold("secret", secure: true)
        #expect(held.forgetSecure() == true)
        #expect(held.forgetSecure() == false)
    }

    @Test func aPasteThatReplacesAHeldDictationSaysWhereItWent() {
        var held = HeldDictation()
        #expect(held.pasteReplaced() == nil)
        _ = held.hold("note", secure: false)
        let plain = held.pasteReplaced()
        #expect(plain?.contains("Recent") == true)
        #expect(held.isEmpty)
        _ = held.hold("secret", secure: true)
        let secret = held.pasteReplaced()
        #expect(secret?.contains("dropped") == true)
        #expect(held.isEmpty)
    }

    /// A dictation held behind the lock screen keeps its notice for the unlock; it goes with the dictation.
    @Test func theNoticeForTheUnlockIsGivenOnceAndGoesWithItsDictation() {
        var held = HeldDictation()
        _ = held.hold("note", secure: false, noticeAtUnlock: "ready")
        #expect(held.hasNoticeAtUnlock)
        #expect(held.noticesAtUnlock() == [nil, "ready"])
        #expect(held.noticesAtUnlock() == [nil, nil])
        _ = held.hold("secret", secure: true, noticeAtUnlock: "ready")
        _ = held.forgetSecure()
        #expect(held.noticesAtUnlock()[1] == nil)
        _ = held.hold("note", secure: false, noticeAtUnlock: "ready")
        _ = held.pasteReplaced()
        #expect(!held.hasNoticeAtUnlock)
    }

    /// The user acted on a notice that said Ctrl+Cmd+V copies the secret; after the return it would
    /// paste the newest transcript instead.
    @Test func aSecretForgottenAtAStepAwayIsAnnouncedAtTheReturn() {
        var held = HeldDictation()
        _ = held.hold("pass", secure: true)
        #expect(held.forgetSecure() == true)
        #expect(held.hasNoticeAtUnlock)
        #expect(held.noticesAtUnlock() == [HeldDictation.droppedWhileAwayNotice, nil])
        #expect(held.noticesAtUnlock() == [nil, nil])
        #expect(!held.hasNoticeAtUnlock)
    }

    @Test func aSecretReadyOnlyAfterTheUserSteppedAwayIsAnnouncedAtTheReturn() {
        var held = HeldDictation()
        held.dropWhileAway()
        #expect(held.noticesAtUnlock() == [HeldDictation.droppedWhileAwayNotice, nil])
        #expect(held.noticesAtUnlock() == [nil, nil])
    }

    @Test func theNoticeWordsEveryWayOfSteppingAway() {
        #expect(HeldDictation.droppedWhileAwayNotice.contains("while you were away"))
    }

    @Test func aStepAwayWithNoSecretHeldAndClearHistoryLeaveNoNotice() {
        var plain = HeldDictation()
        _ = plain.hold("note", secure: false)
        #expect(plain.forgetSecure() == false)
        #expect(!plain.hasNoticeAtUnlock)

        var cleared = HeldDictation()
        _ = cleared.hold("pass", secure: true)
        #expect(cleared.forget() == true)
        #expect(!cleared.hasNoticeAtUnlock)
    }

    /// A dictation held behind the lock after a secret was dropped keeps both notices.
    @Test func aDroppedSecretAndALaterHeldDictationAreBothAnnounced() {
        var held = HeldDictation()
        _ = held.hold("pass", secure: true)
        _ = held.forgetSecure()
        _ = held.hold("note", secure: false, noticeAtUnlock: "ready")
        #expect(held.noticesAtUnlock() == [HeldDictation.droppedWhileAwayNotice, "ready"])
    }

    @Test func aHoldThatReplacesAHeldDictationSaysWhereItWent() {
        var held = HeldDictation()
        #expect(held.hold("pass", secure: true) == nil)
        #expect(held.hold("note", secure: false) == "The earlier dictation from a password field was dropped")
        #expect(held.hold("next", secure: false) == "The earlier held dictation is in Recent")
        #expect(held.pasted(orLast: nil) == .init(text: "next", secure: false))
    }
}

private extension HeldDictation {
    mutating func pasted(orLast last: String?) -> Paste? {
        take(orLast: last).paste
    }

    mutating func takeWithdraws() -> Bool {
        take(orLast: nil).withdrawNotice
    }

    /// The dropped-secret notice, then the held dictation's.
    mutating func noticesAtUnlock() -> [String?] {
        let notices = takeNoticesAtUnlock()
        return [notices.dropped, notices.held]
    }
}
