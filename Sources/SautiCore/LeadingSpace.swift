import Foundation

/// Whether dictated text needs a space before it to sit after the character before the cursor.
/// Curly quotes are judged by their Unicode category alone, so a quote used the other way round
/// gets the other side's rule: no space after the German closing “ in „Hallo“, and a space
/// after the Danish opening » in »Hallo«. A straight quote or apostrophe opens at the start
/// of the field and after a space or an opener; anywhere else it closes, as in "ship it" or students'.
public enum LeadingSpace {
    /// `previous` is read only when the text itself does not rule the space out, and `beforePrevious`
    /// only when `previous` is a straight quote. Nil means the start of the field, or not known.
    public static func needed(before text: String, previous: @autoclosure () -> Character?,
                              beforePrevious: @autoclosure () -> Character? = nil) -> Bool {
        guard let first = text.first, !first.isWhitespace, !closes(first), let previous = previous()
        else { return false }
        guard straightQuotes.contains(previous) else { return !previous.isWhitespace && !opens(previous) }
        guard let before = beforePrevious() else { return false }
        return !before.isWhitespace && !opens(before)
    }

    /// `preceding` ends with the text before the cursor: empty at the start of the field, nil when not known.
    public static func needed(before text: String, preceding: @autoclosure () -> String?) -> Bool {
        guard let first = text.first, !first.isWhitespace, !closes(first), let preceding = preceding(),
              let previous = preceding.last
        else { return false }
        return needed(before: text, previous: previous, beforePrevious: preceding.dropLast().last)
    }

    private static let straightQuotes: Set<Character> = ["\"", "'"]

    private static func closes(_ character: Character) -> Bool {
        ",.;:!?".contains(character) || category(of: character, isAny: [.closePunctuation, .finalPunctuation])
    }

    private static func opens(_ character: Character) -> Bool {
        "\"'/¿¡@".contains(character) || category(of: character, isAny: [.openPunctuation, .initialPunctuation])
    }

    private static func category(of character: Character, isAny categories: [Unicode.GeneralCategory]) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return categories.contains(scalar.properties.generalCategory)
    }
}

/// The end of what Sauti last inserted, to stand in for the text before the cursor when the app
/// does not show it. The caller drops it when the user types. A cursor moved with the mouse is not
/// seen, so it stands in only for the same app, and the same field when both are known, for
/// `lifetime` seconds.
public struct LastInsertion: Sendable, Equatable {
    public static let lifetime: TimeInterval = 120
    public let app: String
    /// Any value that tells one text field from another, if the app shows one.
    public let field: Int?
    public let time: Date
    /// Two characters, enough to tell a closing straight quote from an opening one.
    public let ending: String

    public init(text: String, app: String, field: Int? = nil, time: Date = .now) {
        self.app = app
        self.field = field
        self.time = time
        ending = String(text.suffix(2))
    }

    /// The text to pass as `LeadingSpace.needed(before:preceding:)`'s `preceding`, or nil.
    public func preceding(app: String, field: Int? = nil, now: Date = .now) -> String? {
        guard app == self.app, (0...Self.lifetime).contains(now.timeIntervalSince(time)) else { return nil }
        if let field, let recorded = self.field, field != recorded { return nil }
        return ending
    }
}
