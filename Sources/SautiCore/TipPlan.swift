/// One-time pill messages that teach the commands: a "Ready" hint until the first paste ever, tips
/// after later pastes, spaced out and capped, and a hint for a command said so that it did not fire.
/// The ids of what was shown, or learned by use, are kept in settings.json.
public struct TipPlan: Equatable, Sendable {
    public enum Tip: String, CaseIterable, Sendable {
        case newLine = "new-line"
        case scratchThat = "scratch-that"
        case handsFree = "hands-free"
        case pasteLast = "paste-last"
        case menu

        public func text(trigger: TriggerKey) -> String {
            switch self {
            case .newLine: "Tip: say “new line” or “new paragraph” for a line break"
            case .scratchThat: "Tip: pause, then say “scratch that” to drop a sentence"
            case .handsFree: "Tip: double-tap \(trigger.label) to talk hands-free"
            case .pasteLast: "Tip: Control+Command+V pastes your last dictation again"
            case .menu: "All commands: Sauti menu › \(CheatSheet.menuTitle)"
            }
        }
    }

    public static let commandHintText = "To remove a sentence, pause and say “scratch that” on its own"
    public static let perLaunch = 2
    /// Counts the tips of every build, and features learned by use.
    public static let lifetime = 5
    public static let pastesBetween = 2
    /// Set at the first paste ever: the "Ready" hint stops, and no tip follows that paste.
    static let firstPasteID = "ready"
    static let commandHintID = "command-hint"
    private static let marks: Set<String> = [firstPasteID, commandHintID]

    public private(set) var shown: [String]
    private let canSave: Bool
    private var readyOffered = false
    private var tipsThisLaunch = 0
    private var pastesSinceTip = 0

    /// With `canSave` false, as when settings.json could not be read, nothing shows and `shown` stays.
    public init(shown: [String], canSave: Bool) {
        self.shown = shown
        self.canSave = canSave
    }

    public static func readyText(trigger: TriggerKey) -> String {
        "Ready: hold \(trigger.label) and speak"
    }

    /// The "Ready" hint, once a launch, until the first paste ever.
    public mutating func engineReady(hasWarnings: Bool, trigger: TriggerKey) -> String? {
        guard canSave, !readyOffered, !hasWarnings, !shown.contains(Self.firstPasteID) else { return nil }
        readyOffered = true
        return Self.readyText(trigger: trigger)
    }

    /// A feature the user has used needs no tip.
    public mutating func used(_ tip: Tip) {
        mark(tip.rawValue)
    }

    /// The tip to show after a successful paste, if any. It counts only once `didShow` says it showed.
    public mutating func afterPaste(raisedMessage: Bool) -> Tip? {
        guard canSave else { return nil }
        guard shown.contains(Self.firstPasteID) else {
            if !raisedMessage { mark(Self.firstPasteID) }
            return nil
        }
        pastesSinceTip += 1
        let shownEver = Set(shown).subtracting(Self.marks).count
        guard !raisedMessage, pastesSinceTip >= Self.pastesBetween, tipsThisLaunch < Self.perLaunch,
              shownEver < Self.lifetime
        else { return nil }
        return Tip.allCases.first { !shown.contains($0.rawValue) }
    }

    public mutating func didShow(_ tip: Tip) {
        mark(tip.rawValue)
        tipsThisLaunch += 1
        pastesSinceTip = 0
    }

    /// For a command said so that it did not fire; once ever, and only for a dictation that raised
    /// no other message.
    public mutating func commandHint(raisedMessage: Bool) -> String? {
        guard canSave, !raisedMessage, !shown.contains(Self.commandHintID) else { return nil }
        mark(Self.commandHintID)
        return Self.commandHintText
    }

    private mutating func mark(_ id: String) {
        guard canSave, !shown.contains(id) else { return }
        shown = shown + [id]
    }
}
