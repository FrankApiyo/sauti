import Foundation
import Testing
@testable import SautiCore

@Suite struct ClipboardPolicyTests {
    @Test func secureInputCopiesConcealedTextKeepsItOutOfHistoryAndRestoresLater() {
        let plan = ClipboardPolicy.plan(secureInput: true, canPostEvents: true)
        #expect(!plan.pressesPaste)
        #expect(plan.markers == [ClipboardPolicy.transientType, ClipboardPolicy.concealedType])
        #expect(!plan.keepInHistory)
        #expect(plan.restoreAfter == 30)
        #expect(plan.message?.contains("Secure input is on") == true)
    }

    @Test func normalInsertPastesTransientTextKeptInHistory() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: true)
        #expect(plan.pressesPaste)
        #expect(plan.markers == [ClipboardPolicy.transientType])
        #expect(plan.keepInHistory)
        #expect(plan.message == nil)
    }

    @Test func withoutPermissionToPostKeysTheTextIsLeftOnTheClipboard() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: false)
        #expect(!plan.pressesPaste)
        #expect(plan.restoreAfter == nil)
        #expect(plan.keepInHistory)
        #expect(plan.message == "Allow Accessibility to paste: copied")
    }

    @Test func secureInputWinsOverMissingPermission() {
        let secure = ClipboardPolicy.plan(secureInput: true, canPostEvents: true)
        #expect(ClipboardPolicy.plan(secureInput: true, canPostEvents: false) == secure)
    }

    @Test(arguments: [(true, true), (false, true), (false, false)])
    func everyInsertPlanIsHostOnly(secureInput: Bool, canPostEvents: Bool) {
        #expect(ClipboardPolicy.plan(secureInput: secureInput, canPostEvents: canPostEvents).hostOnly)
    }

    @Test func aRestoredTransientOrConcealedItemStaysOnThisMac() {
        let text = "public.utf8-plain-text"
        #expect(ClipboardPolicy.restoreHostOnly(savedTypes: [[text, ClipboardPolicy.transientType]]))
        #expect(ClipboardPolicy.restoreHostOnly(savedTypes: [[text], [ClipboardPolicy.concealedType]]))
        #expect(!ClipboardPolicy.restoreHostOnly(savedTypes: [[text]]))
        #expect(!ClipboardPolicy.restoreHostOnly(savedTypes: []))
    }

    /// The notice names the System Settings pane as macOS spells it.
    @Test func theUnreadableNoticeNamesThePane() {
        #expect(ClipboardPolicy.unreadableNotice.contains("Privacy & Security › Paste from Other Apps"))
    }

    /// Secure input is off by then (that is why the text was held), and nothing is pasted.
    @Test func aHeldSecretIsCopiedWithoutClaimingSecureInputIsOn() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: true, heldSecret: true)
        #expect(!plan.pressesPaste)
        #expect(plan.restoreAfter == ClipboardPolicy.secureRestoreDelay)
        #expect(!plan.keepInHistory)
        #expect(plan.markers.contains(ClipboardPolicy.concealedType))
        #expect(plan.message?.contains("Secure input is on") == false)
        #expect(plan.message?.contains("Cmd+V") == true)
    }
}

@Suite struct ClipboardRestoreTests {
    private let text = "public.utf8-plain-text"
    private let rtf = "public.rtf"
    private let bytes = Data("x".utf8)

    @Test func withheldDataIsLeftAlone() {
        #expect(ClipboardPolicy.restoreAction(listedTypes: [[text]], readData: [[:]]) == .leaveAlone)
    }

    @Test func oneWithheldItemAmongReadableOnesIsLeftAlone() {
        let action = ClipboardPolicy.restoreAction(listedTypes: [[text], [rtf]], readData: [[text: bytes], [:]])
        #expect(action == .leaveAlone)
    }

    @Test func readableItemsAreRestored() {
        let action = ClipboardPolicy.restoreAction(listedTypes: [[text, rtf]], readData: [[text: bytes, rtf: bytes]])
        #expect(action == .restore)
    }

    @Test func anItemWithSomeTypesReadIsRestored() {
        #expect(ClipboardPolicy.restoreAction(listedTypes: [[text, rtf]], readData: [[text: bytes]]) == .restore)
    }

    @Test func anItemThatListsNoTypesIsNotTakenAsWithheld() {
        #expect(ClipboardPolicy.restoreAction(listedTypes: [[]], readData: [[:]]) == .restore)
    }

    @Test func anEmptyClipboardIsRestoredAsEmpty() {
        #expect(ClipboardPolicy.restoreAction(listedTypes: [], readData: []) == .restore)
    }

    @Test func anUnreadableClipboardStillPastesButIsNotRestored() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: true).withUnreadableClipboard(noticeShown: false)
        #expect(plan.pressesPaste)
        #expect(plan.restoreAfter == nil)
        #expect(plan.message == ClipboardPolicy.unreadableNotice)
    }

    @Test func theUnreadableNoticeIsShownOnce() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: true).withUnreadableClipboard(noticeShown: true)
        #expect(plan.restoreAfter == nil)
        #expect(plan.message == nil)
    }

    private let limit = ClipboardPolicy.snapshotByteLimit

    @Test func aClipboardOverTheByteLimitIsNotKept() {
        let (_, action) = ClipboardPolicy.snapshot(listedTypes: [[text], [rtf]]) { index, _ in
            Data(count: index == 0 ? limit / 2 : limit / 2 + 1)
        }
        #expect(action == .tooLarge)
    }

    @Test func aClipboardAtTheByteLimitIsKept() {
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text, rtf]]) { _, type in
            Data(count: type == text ? limit / 2 : limit / 2)
        }
        #expect(action == .restore)
        #expect(items.map { $0.values.map(\.count).reduce(0, +) } == [limit])
    }

    /// Each read can make the owner app render a type, so reading stops once the limit is passed.
    @Test func readingStopsOnceTheLimitIsPassed() {
        var reads: [String] = []
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text, rtf], [text]]) { index, type in
            reads.append("\(index):\(type)")
            return Data(count: limit + 1)
        }
        #expect(action == .tooLarge)
        #expect(reads == ["0:\(text)"])
        #expect(items.isEmpty)
    }

    @Test func aSnapshotOfReadableItemsIsRestored() {
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text, rtf]]) { _, _ in bytes }
        #expect(action == .restore)
        #expect(items == [[text: bytes, rtf: bytes]])
    }

    @Test func aSnapshotWithWithheldDataIsLeftAlone() {
        let (_, action) = ClipboardPolicy.snapshot(listedTypes: [[text]]) { _, _ in nil }
        #expect(action == .leaveAlone)
    }

    @Test func aTooLargeClipboardStillPastesButIsNotRestoredAndSaysWhy() {
        let plan = ClipboardPolicy.plan(secureInput: false, canPostEvents: true).withTooLargeClipboard()
        #expect(plan.pressesPaste)
        #expect(plan.restoreAfter == nil)
        #expect(plan.message == ClipboardPolicy.tooLargeNotice)
    }

    /// The secure plan clears the clipboard at its deadline; the user's large item does not come back.
    @Test func secureInputKeepsItsDeadlineAndSaysTheCopiedItemIsGoneWhenTheClipboardIsTooLarge() {
        let secure = ClipboardPolicy.plan(secureInput: true, canPostEvents: true)
        let plan = secure.withTooLargeClipboard()
        #expect(plan.restoreAfter == ClipboardPolicy.secureRestoreDelay)
        #expect(plan.message?.hasPrefix(secure.message ?? "missing") == true)
        #expect(plan.message?.contains("your copied item was too large to keep") == true)
    }

    @Test func aTypeThatGivesNoDataIsSkippedAndTheRestIsKept() {
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text, rtf]]) { _, type in
            type == rtf ? nil : bytes
        }
        #expect(action == .restore)
        #expect(items == [[text: bytes]])
    }

    @Test func aClipboardFoundTooLargeIsNotReadAgainUntilItChanges() {
        #expect(ClipboardPolicy.knownTooLarge(at: 12, current: 12))
        #expect(!ClipboardPolicy.knownTooLarge(at: 12, current: 13))
        #expect(!ClipboardPolicy.knownTooLarge(at: nil, current: 12))
    }

    @Test func aRestoreStillOursPutsTheClipboardBack() {
        #expect(ClipboardPolicy.shouldRestore(pending: 7, scheduled: 7, current: 7))
    }

    @Test func aRestoreTakenOverByALaterInsertIsSkipped() {
        #expect(!ClipboardPolicy.shouldRestore(pending: 9, scheduled: 7, current: 9))
        #expect(!ClipboardPolicy.shouldRestore(pending: nil, scheduled: 7, current: 7))
    }

    @Test func aRestoreAfterTheUserCopiedIsSkipped() {
        #expect(!ClipboardPolicy.shouldRestore(pending: 7, scheduled: 7, current: 8))
    }

    @Test func secureInputKeepsItsMessageAndDeadlineWhenTheClipboardIsUnreadable() {
        let secure = ClipboardPolicy.plan(secureInput: true, canPostEvents: true)
        let plan = secure.withUnreadableClipboard(noticeShown: false)
        #expect(plan.restoreAfter == ClipboardPolicy.secureRestoreDelay)
        #expect(plan.message == secure.message)
        #expect(plan.markers == secure.markers)
        #expect(!plan.keepInHistory)
    }

    /// A password manager clears its concealed item once, at its deadline; one put back after that stays.
    @Test func aConcealedItemIsNotReadOrKept() {
        var reads: [String] = []
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text], [text, ClipboardPolicy.concealedType]]) {
            index, type in
            reads.append("\(index):\(type)")
            return bytes
        }
        #expect(action == .concealed)
        #expect(items.isEmpty)
        #expect(reads.isEmpty)
    }

    @Test func clearingACopiedPasswordAtTheDeadlineSaysSo() {
        let notice = ClipboardPolicy.restoreNotice(savedItemConcealed: true, pending: 7, scheduled: 7, current: 7)
        #expect(notice == "Copied password cleared. Copy it again.")
    }

    /// The clipboard is the user's again: nothing was cleared.
    @Test func noNoticeWhenTheUserCopiedSinceOrTheItemWasNotConcealed() {
        #expect(ClipboardPolicy.restoreNotice(savedItemConcealed: true, pending: 7, scheduled: 7, current: 8) == nil)
        #expect(ClipboardPolicy.restoreNotice(savedItemConcealed: true, pending: 9, scheduled: 7, current: 9) == nil)
        #expect(ClipboardPolicy.restoreNotice(savedItemConcealed: false, pending: 7, scheduled: 7, current: 7) == nil)
    }

    @Test func theSameItemWithoutTheConcealedMarkerIsKept() {
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[text], [text, ClipboardPolicy.transientType]]) {
            _, _ in bytes
        }
        #expect(action == .restore)
        #expect(items == [[text: bytes], [text: bytes, ClipboardPolicy.transientType: bytes]])
    }

    @Test func aWithheldFirstTypeDoesNotDropTheTypesAfterIt() {
        let (items, action) = ClipboardPolicy.snapshot(listedTypes: [[rtf, text]]) { _, type in
            type == rtf ? nil : bytes
        }
        #expect(action == .restore)
        #expect(items == [[text: bytes]])
    }
}
