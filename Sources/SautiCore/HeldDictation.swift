/// What Control+Command+V pastes: the newest dictation that was held rather than pasted, or else
/// the newest transcript in history. Text spoken under secure input is copied once, then forgotten.
/// A change that drops or replaces the held dictation says so, for its notice to be withdrawn.
public struct HeldDictation: Sendable {
    public struct Paste: Equatable, Sendable {
        public let text: String
        public let secure: Bool

        public init(text: String, secure: Bool) {
            self.text = text
            self.secure = secure
        }
    }

    private var held: Paste?
    /// The notice for a dictation held behind the lock screen, shown once the user is back.
    private var noticeAtUnlock: String?
    /// A secret was dropped because the user stepped away; said once they are back.
    private var droppedWhileAway = false

    public static let droppedWhileAwayNotice = "A dictation spoken under secure input was dropped while you were away"

    public init() {}

    public var isEmpty: Bool { held == nil }

    public var hasNoticeAtUnlock: Bool { noticeAtUnlock != nil || droppedWhileAway }

    /// The notice for the held dictation it replaces, as `pasteReplaced` gives it.
    public mutating func hold(_ text: String, secure: Bool, noticeAtUnlock: String? = nil) -> String? {
        let replaced = pasteReplaced()
        held = Paste(text: text, secure: secure)
        self.noticeAtUnlock = noticeAtUnlock
        return replaced
    }

    /// A secret whose text was ready only after the user stepped away.
    public mutating func dropWhileAway() {
        droppedWhileAway = true
    }

    /// The notices for the user's return: a dropped secret, then the held dictation.
    public mutating func takeNoticesAtUnlock() -> (dropped: String?, held: String?) {
        defer {
            noticeAtUnlock = nil
            droppedWhileAway = false
        }
        return (droppedWhileAway ? Self.droppedWhileAwayNotice : nil, noticeAtUnlock)
    }

    /// The text to paste now, with true when a secure held dictation went with it.
    /// `last` is the newest transcript in history.
    public mutating func take(orLast last: String?) -> (paste: Paste?, withdrawNotice: Bool) {
        guard let held else { return (last.map { Paste(text: $0, secure: false) }, false) }
        guard held.secure else { return (held, false) }
        return (held, forget())
    }

    /// A newer dictation was pasted, so Control+Command+V no longer gives the held one. The
    /// notice to show in place of the held one's, or nil when nothing was held.
    public mutating func pasteReplaced() -> String? {
        guard let held else { return nil }
        _ = forget()
        return held.secure
            ? "The earlier dictation from a password field was dropped" : "The earlier held dictation is in Recent"
    }

    /// For sleep, the lock screen and a switch to another user's session, after which a secret
    /// should not wait at a key press. True when a dictation was dropped; the user is told at the return.
    public mutating func forgetSecure() -> Bool {
        guard held?.secure == true else { return false }
        droppedWhileAway = forget()
        return droppedWhileAway
    }

    /// True when a dictation was dropped. Says nothing at the return: the user asked for it.
    public mutating func forget() -> Bool {
        let dropped = held != nil
        held = nil
        noticeAtUnlock = nil
        return dropped
    }
}
