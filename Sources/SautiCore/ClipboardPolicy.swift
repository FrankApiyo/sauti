import Foundation

/// How one insert borrows the clipboard: whether Cmd+V is pressed, how the text is
/// marked for clipboard managers, when the user's clipboard is put back, and whether
/// the text may be kept in history.
public struct ClipboardPlan: Equatable, Sendable {
    public var pressesPaste: Bool
    public var markers: Set<String>
    /// Keeps the text off the user's other devices (Universal Clipboard).
    public var hostOnly: Bool
    /// Seconds until the user's clipboard is put back; nil leaves the text on the clipboard.
    public var restoreAfter: Double?
    public var keepInHistory: Bool
    /// Shown to the user instead of hiding the overlay.
    public var message: String?
}

public enum ClipboardPolicy {
    /// Clipboard managers skip items with this type (http://nspasteboard.org).
    public static let transientType = "org.nspasteboard.TransientType"
    /// Clipboard managers hide items with this type and avoid saving them to disk (http://nspasteboard.org).
    public static let concealedType = "org.nspasteboard.ConcealedType"

    /// Reading the clipboard does not change its change count, so Sauti cannot tell when the
    /// app has pasted; this is how long a busy app gets to handle Cmd+V.
    public static let pasteRestoreDelay = 1.2
    /// The user pastes by hand under secure input, so the clipboard is kept for longer.
    public static let secureRestoreDelay = 30.0
    public static let unreadableNotice =
        "Clipboard can't be kept: allow Sauti under Privacy & Security › Paste from Other Apps"

    /// Under secure input the text may be meant for a password field: it is concealed from
    /// clipboard managers and kept out of history. A `heldSecret` (text spoken under secure input
    /// and held for Ctrl+Cmd+V) is copied the same way. Without permission to post keys, Cmd+V
    /// would be dropped, so the text stays on the clipboard for the user to paste.
    public static func plan(secureInput: Bool, canPostEvents: Bool, heldSecret: Bool = false) -> ClipboardPlan {
        if secureInput || heldSecret {
            let seconds = Int(secureRestoreDelay)
            let message = heldSecret
                ? "Copied for \(seconds) s: click the password field and press Cmd+V"
                : "Secure input is on (password field or secure keyboard entry): copied for \(seconds) s, press Cmd+V"
            return ClipboardPlan(
                pressesPaste: false, markers: [transientType, concealedType], hostOnly: true, restoreAfter: secureRestoreDelay,
                keepInHistory: false, message: message)
        }
        guard canPostEvents else {
            return ClipboardPlan(
                pressesPaste: false, markers: [transientType], hostOnly: true, restoreAfter: nil, keepInHistory: true,
                message: "Allow Accessibility to paste: copied")
        }
        return ClipboardPlan(
            pressesPaste: true, markers: [transientType], hostOnly: true, restoreAfter: pasteRestoreDelay, keepInHistory: true,
            message: nil)
    }
}

public enum RestoreAction: Equatable, Sendable {
    case restore, leaveAlone
    /// The clipboard holds more than `ClipboardPolicy.snapshotByteLimit`, so it is not copied.
    case tooLarge
    /// An item is marked `ClipboardPolicy.concealedType`: it is not copied, and the clipboard is
    /// cleared rather than put back, as its owner would have cleared it.
    case concealed
}

extension ClipboardPolicy {
    /// An item that lists types but gives no data was withheld (pasteboard privacy set to
    /// Deny): writing it back would leave the clipboard empty.
    public static func restoreAction(listedTypes: [[String]], readData: [[String: Data]]) -> RestoreAction {
        let withheld = zip(listedTypes, readData).contains { listed, read in !listed.isEmpty && read.isEmpty }
        return withheld ? .leaveAlone : .restore
    }

    /// A restore keeps the user's item as reachable as it was, except that an item marked
    /// transient or concealed is not offered to other devices.
    public static func restoreHostOnly(savedTypes: [[String]]) -> Bool {
        savedTypes.joined().contains { $0 == transientType || $0 == concealedType }
    }

    /// Whether the restore scheduled when Sauti wrote change count `scheduled` puts the user's
    /// clipboard back: no later insert took it over (`pending`) and nobody copied since (`current`).
    public static func shouldRestore(pending: Int?, scheduled: Int, current: Int) -> Bool {
        pending == scheduled && current == scheduled
    }

    public static let concealedClearedNotice = "Copied password cleared. Copy it again."

    /// Said at the deadline that clears the clipboard in place of a concealed item Sauti did not
    /// keep; nothing when the user copied since, which leaves their copy alone.
    public static func restoreNotice(savedItemConcealed: Bool, pending: Int?, scheduled: Int, current: Int) -> String? {
        guard savedItemConcealed, shouldRestore(pending: pending, scheduled: scheduled, current: current) else {
            return nil
        }
        return concealedClearedNotice
    }

    /// The most clipboard data Sauti holds to put back. Images and spreadsheet ranges can be
    /// rendered on demand at many megabytes per type.
    public static let snapshotByteLimit = 32 * 1024 * 1024
    public static let tooLargeNotice = "Your copied item was too large to keep: the clipboard now holds the dictation"

    /// A clipboard found too large is not read again until something else is copied.
    public static func knownTooLarge(at tooLargeAt: Int?, current: Int) -> Bool {
        tooLargeAt == current
    }

    /// Reads the listed types of each item with `data(item, type)` and decides how to restore them.
    /// Each call loads every type in full: the size of a type is known only once it is read.
    /// Reading stops once the data passes `snapshotByteLimit`; then nothing is kept. A concealed
    /// item is not read at all.
    public static func snapshot(listedTypes: [[String]], data: (Int, String) -> Data?)
        -> (items: [[String: Data]], action: RestoreAction)
    {
        if listedTypes.joined().contains(concealedType) { return ([], .concealed) }
        var items: [[String: Data]] = []
        var total = 0
        for (index, types) in listedTypes.enumerated() {
            var item: [String: Data] = [:]
            for type in types {
                guard let read = data(index, type) else { continue }
                total += read.count
                guard total <= snapshotByteLimit else { return ([], .tooLarge) }
                item[type] = read
            }
            items.append(item)
        }
        return (items, restoreAction(listedTypes: listedTypes, readData: items))
    }
}

extension ClipboardPlan {
    /// The text is still inserted, but the user's clipboard cannot be put back. Concealed
    /// text is still taken off the clipboard at its deadline, which leaves the clipboard empty.
    public func withUnreadableClipboard(noticeShown: Bool) -> ClipboardPlan {
        var plan = self
        if !markers.contains(ClipboardPolicy.concealedType) { plan.restoreAfter = nil }
        plan.message = message ?? (noticeShown ? nil : ClipboardPolicy.unreadableNotice)
        return plan
    }

    /// As an unreadable clipboard, with the size as the reason, said each time, also after the
    /// secure message, whose deadline clears the clipboard rather than putting the item back.
    public func withTooLargeClipboard() -> ClipboardPlan {
        var plan = withUnreadableClipboard(noticeShown: true)
        plan.message = message.map { "\($0); your copied item was too large to keep" } ?? ClipboardPolicy.tooLargeNotice
        return plan
    }
}
