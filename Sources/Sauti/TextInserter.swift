import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SautiCore

/// Puts text at the cursor through the clipboard, as ClipboardPolicy plans it.
@MainActor
enum TextInserter {
    /// Tags keystrokes Sauti posts so its own event tap ignores them.
    nonisolated static let syntheticEventMarker: Int64 = 0x5341_5554

    /// The user's clipboard, held until it is put back. Back-to-back dictations reuse it
    /// rather than snapshotting the previous transcript. `concealed` is Sauti's own text;
    /// `savedConcealed` is a user's item that was not kept, so the deadline clears the clipboard.
    private static var pendingRestore: (items: [[String: Data]], changeCount: Int, concealed: Bool,
                                        savedConcealed: Bool)?
    private static var unreadableNoticeShown = false

    private static var lastInsert: Task<Void, Never>?
    /// The end of the last paste, for an app that does not show the text before the cursor, with
    /// the count of key presses that had reached apps by then: a key press since means the user typed.
    private static var lastInsertion: (record: LastInsertion, keyPresses: Int)?
    /// When Sauti last pressed Cmd+V; the app reads the clipboard some time after that.
    private(set) static var lastPasteAt: ContinuousClock.Instant?
    /// The change count of a clipboard found too large to keep, so it is not read again.
    private static var tooLargeAt: Int?
    /// Called when a pending restore comes due, whether or not the user has copied something since.
    static var onClipboardRestored: (() -> Void)?
    /// Called with a notice for the user when a pending restore comes due.
    static var onRestoreNotice: ((String) -> Void)?

    /// For an app switch, after which the cursor is somewhere else.
    static func forgetLastInsertion() {
        lastInsertion = nil
    }

    /// Runs inserts one at a time, in the order they were asked for. `work` prepares and then
    /// commits one insert.
    static func serially(_ work: @escaping @MainActor () async -> Void) async {
        let previous = lastInsert
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        lastInsert = task
        await task.value
    }

    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// What an insert needs that waits on other apps: the text before the cursor and the user's
    /// clipboard. Both are read off the main thread.
    struct Prepared {
        fileprivate let canPostEvents: Bool
        fileprivate let focus: FocusContext.Reading
        fileprivate let clipboard: ClipboardRead
    }

    static func prepare() async -> Prepared {
        let canPostEvents = CGPreflightPostEventAccess()
        let readsFocus = canPostEvents && !Session.secureInput
        let focus = readsFocus ? await offMain { FocusContext.read() } : FocusContext.Reading()
        let clipboard = await savedClipboard(.general)
        return Prepared(canPostEvents: canPostEvents, focus: focus, clipboard: clipboard)
    }

    /// Writes the text, presses Cmd+V and schedules the restore, without waiting, so the app that
    /// gets the text is the one the caller just checked. `keyPresses` counts the key presses that
    /// have reached apps so far.
    static func commit(_ text: String, _ prepared: Prepared, secureInput: Bool, heldSecret: Bool = false,
                       keyPresses: Int) -> ClipboardPlan {
        let plan = ClipboardPolicy.plan(secureInput: secureInput, canPostEvents: prepared.canPostEvents,
                                        heldSecret: heldSecret)
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let focus = plan.pressesPaste ? prepared.focus : FocusContext.Reading()
        let ownLast = lastInsertion.flatMap { $0.keyPresses == keyPresses ? $0.record : nil }
        let preceding = focus.preceding ?? app.flatMap { ownLast?.preceding(app: $0, field: focus.field) }
        let finalText = plan.pressesPaste && LeadingSpace.needed(before: text, preceding: preceding) ? " " + text : text
        let pasteboard = NSPasteboard.general
        var done = plan
        var saved: [[String: Data]] = []
        if plan.restoreAfter != nil {
            switch prepared.clipboard.action {
            case .restore: saved = prepared.clipboard.items
            case .concealed: saved = []
            case .leaveAlone: done = plan.withUnreadableClipboard(noticeShown: unreadableNoticeShown)
            case .tooLarge: done = plan.withTooLargeClipboard()
            }
        }
        if done.message == ClipboardPolicy.unreadableNotice { unreadableNoticeShown = true }
        write(finalText, to: pasteboard, plan: done)
        scheduleRestore(saved, on: pasteboard, after: done.restoreAfter,
                        concealed: done.markers.contains(ClipboardPolicy.concealedType),
                        savedConcealed: prepared.clipboard.action == .concealed)
        if done.pressesPaste {
            pressPaste()
            lastPasteAt = .now
        }
        let pasted = done.pressesPaste ? app.map { LastInsertion(text: finalText, app: $0, field: focus.field) } : nil
        lastInsertion = pasted.map { ($0, keyPresses) }
        return done
    }

    private static func scheduleRestore(_ items: [[String: Data]], on pasteboard: NSPasteboard, after delay: Double?,
                                        concealed: Bool, savedConcealed: Bool) {
        let ours = pasteboard.changeCount
        guard let delay else {
            pendingRestore = nil
            return
        }
        pendingRestore = (items, ours, concealed, savedConcealed)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            restorePending(scheduled: ours, on: pasteboard)
        }
    }

    static var restoreIsPending: Bool { pendingRestore != nil }

    /// Concealed text that Sauti copied for the user is still on the clipboard.
    static var concealedCopyPending: Bool { pendingRestore?.concealed == true }

    /// Puts the user's clipboard back now rather than at its deadline, as at quit.
    static func restorePendingNow() {
        guard let pending = pendingRestore else { return }
        restorePending(scheduled: pending.changeCount, on: .general)
    }

    /// An empty saved clipboard (unreadable under secure input, or a concealed item) is cleared, so
    /// the text goes.
    private static func restorePending(scheduled: Int, on pasteboard: NSPasteboard) {
        guard let pending = pendingRestore, pending.changeCount == scheduled else { return }
        pendingRestore = nil
        onClipboardRestored?()
        let current = pasteboard.changeCount
        guard ClipboardPolicy.shouldRestore(pending: pending.changeCount, scheduled: scheduled, current: current)
        else { return }
        restore(pending.items, to: pasteboard)
        let notice = ClipboardPolicy.restoreNotice(savedItemConcealed: pending.savedConcealed,
                                                   pending: pending.changeCount, scheduled: scheduled, current: current)
        if let notice { onRestoreNotice?(notice) }
    }

    /// The user's clipboard to put back: still held from an earlier insert, or read now. A read
    /// that the user's own copy overtook is read again once. Each read loads every type in full,
    /// so a clipboard found too large is not read again until it changes.
    private static func savedClipboard(_ pasteboard: NSPasteboard) async -> ClipboardRead {
        let current = pasteboard.changeCount
        if let pending = pendingRestore, pending.changeCount == current {
            return ClipboardRead(items: pending.items, action: pending.savedConcealed ? .concealed : .restore,
                                 changeCount: pending.changeCount)
        }
        if ClipboardPolicy.knownTooLarge(at: tooLargeAt, current: current) {
            return ClipboardRead(items: [], action: .tooLarge, changeCount: current)
        }
        var read = await offMain { readClipboard() }
        if read.changeCount != pasteboard.changeCount { read = await offMain { readClipboard() } }
        tooLargeAt = read.action == .tooLarge ? read.changeCount : nil
        return read
    }

    fileprivate struct ClipboardRead: Sendable {
        let items: [[String: Data]]
        let action: RestoreAction
        let changeCount: Int
    }

    /// The user's clipboard as macOS gives it to Sauti.
    private nonisolated static func readClipboard() -> ClipboardRead {
        let pasteboard = NSPasteboard.general
        let changeCount = pasteboard.changeCount
        guard pasteboard.accessBehavior != .alwaysDeny else {
            return ClipboardRead(items: [], action: .leaveAlone, changeCount: changeCount)
        }
        let items = pasteboard.pasteboardItems ?? []
        let read = ClipboardPolicy.snapshot(listedTypes: items.map { $0.types.map(\.rawValue) }) { index, type in
            items[index].data(forType: NSPasteboard.PasteboardType(type))
        }
        return ClipboardRead(items: read.items, action: read.action, changeCount: changeCount)
    }

    private static func offMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await Task.detached(priority: .userInitiated, operation: work).value
    }

    private static func write(_ text: String, to pasteboard: NSPasteboard, plan: ClipboardPlan) {
        pasteboard.prepareForNewContents(with: plan.hostOnly ? .currentHostOnly : [])
        pasteboard.setString(text, forType: .string)
        plan.markers.forEach { pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType($0)) }
    }

    private static func restore(_ saved: [[String: Data]], to pasteboard: NSPasteboard) {
        let hostOnly = ClipboardPolicy.restoreHostOnly(savedTypes: saved.map { Array($0.keys) })
        pasteboard.prepareForNewContents(with: hostOnly ? .currentHostOnly : [])
        guard !saved.isEmpty else { return }
        pasteboard.writeObjects(saved.map { types in
            let item = NSPasteboardItem()
            types.forEach { item.setData($1, forType: NSPasteboard.PasteboardType($0)) }
            return item
        })
    }

    private static func pressPaste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = KeyboardLayout.keyCode(for: "v", withCommand: true) ?? CGKeyCode(kVK_ANSI_V)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
            event?.post(tap: .cghidEventTap)
        }
    }
}

/// Finds the key that types a character in the current keyboard layout, so Cmd+V
/// still works on Dvorak, AZERTY and other layouts.
enum KeyboardLayout {
    static func keyCode(for character: Character, withCommand: Bool) -> CGKeyCode? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return KeyLookup.keyCode(for: character, withCommand: withCommand, layoutData: data,
                                 keyboardType: UInt32(LMGetKbdType()))
    }
}

/// Reads the text before the cursor through Accessibility, where the app exposes it.
enum FocusContext {
    struct Reading: Sendable {
        /// Up to two characters before the cursor: empty at the start of the field, nil when not known.
        var preceding: String?
        /// Tells the focused text field from another, when the app shows one.
        var field: Int?
    }

    static func read() -> Reading {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID()
        else { return Reading() }
        let field = element as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.15)
        return Reading(preceding: textBeforeCursor(in: field), field: Int(bitPattern: CFHash(field)))
    }

    /// Two UTF-16 units, so a closing straight quote is told from an opening one and an emoji is read whole.
    private static func textBeforeCursor(in field: AXUIElement) -> String? {
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range), range.location >= 0 else { return nil }
        guard range.location > 0 else { return "" }
        var before = CFRange(location: max(0, range.location - 2), length: min(2, range.location))
        guard let query = AXValueCreate(.cfRange, &before) else { return nil }
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString, query, &result) == .success
        else { return nil }
        return result as? String
    }
}

enum Session {
    /// A password field or Secure Keyboard Entry has the keyboard.
    static var secureInput: Bool { IsSecureEventInputEnabled() }

    /// The screen is locked, or another user's session is in front (fast user switching).
    static var screenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return info["CGSSessionScreenIsLocked"] as? Bool == true || info[kCGSessionOnConsoleKey] as? Bool == false
    }
}
