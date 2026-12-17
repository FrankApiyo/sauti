import Foundation

/// Rule-based tidying of a raw transcript. Each rule leaves text alone when it has nothing to do.
public enum TextRules {
    /// Only the first letter may be a capital: "HMM", "UM" and "AH" are names or units.
    private static let filler = #"(?<![\w-])(?:[Uu]m+|[Uu]h+m*|[Ee]rm+|[Aa]h+|[Hh]mm+)(?![\w-]),?[ \t]*"#
    private static let paragraph = command(#"new paragraph"#)
    private static let line = command(#"new ?line"#)

    /// A spoken command, unless a determiner comes before it or "of" (not "of course"), "character(s)" or a hyphen after it:
    /// then the words are part of the sentence ("a new line of shoes", "the newline character").
    private static func command(_ words: String) -> String {
        let determiner = "a|an|the|this|that|my|your|our|their|its"
            + "|another|each|every|trailing|extra|blank|empty|missing"
        return #"(?i)[ \t]*(?<!\b(?:"# + determiner + #")\s)\b"# + words
            + #"\b(?!-|\s+(?:of(?!\s+course\b)|chars?|characters?)\b)[,.]?[ \t]*"#
    }

    /// The word after a removed filler is capitalised when the filler opened a sentence. A filler spoken as its own
    /// sentence ("Um.") takes its stop with it, also after "..." or "p.m."; a stop that starts a word (".env") stays.
    public static func removeFillers(_ text: String, capitalizingSentenceStarts capitalizing: Bool = true) -> String {
        guard let regex = try? NSRegularExpression(pattern: filler) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        let kept = zip([0] + matches.map { NSMaxRange($0.range) }, matches.map(\.range.location) + [ns.length])
            .map { ns.substring(with: NSRange(location: $0, length: $1 - $0)) }
        let joined = kept.enumerated().reduce(into: "") { text, element in
            let opens = startsSentence(after: text)
            let endsInStop = text.reversed().first { !isBlank($0) }.map { ".!?\u{2026}".contains($0) } ?? false
            let afterFiller = element.offset > 0 && (opens || endsInStop)
            let piece = afterFiller
                ? replacing(#"^[.!?\x{2026}]+(?=\s|$)"#, in: element.element, with: "") : element.element
            text += capitalizing && opens ? capitalizingFirstCharacter(piece) : piece
        }
        let tidied = normalize(joined)
        return capitalizing ? capitalizeLineStarts(tidied) : tidied
    }

    /// "new line" and "new paragraph" become line breaks, also at either end of the text.
    public static func applySpokenCommands(_ text: String, capitalizingSentenceStarts capitalizing: Bool = true) -> String {
        let broken = replacing(line, in: replacing(paragraph, in: text, with: "\n\n"), with: "\n")
        guard broken != text else { return text }
        return keepingEdgeBreaks(tidy(broken)) { body in capitalizing ? capitalizeLineStarts(body) : body }
    }

    /// Runs `transform` on the text between the line breaks at its start and end, and keeps those breaks.
    static func keepingEdgeBreaks(_ text: String, _ transform: (String) -> String) -> String {
        let leading = text.prefix(while: \.isNewline)
        let rest = text.dropFirst(leading.count)
        let trailing = rest.reversed().prefix(while: \.isNewline)
        return leading + transform(String(rest.dropLast(trailing.count))) + String(trailing)
    }

    /// Collapses spaces, removes spaces before punctuation and stray punctuation at line starts.
    /// Punctuation that starts a word (".env", ":)", "../src") is part of the word and keeps its space.
    /// A bare ".." cannot be told from an ellipsis, so "cd .." closes up.
    public static func normalize(_ text: String) -> String {
        tidy(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func tidy(_ text: String) -> String {
        var t = replacing(#"[ \t]+"#, in: text, with: " ")
        t = replacing(#" +([,.;:!?]+)(?=[\s"\x{201D}\x{2019}\x{BB}]|$)"#, in: t, with: "$1")
        t = replacing(#",{2,}"#, in: t, with: ",")
        t = replacing(#",([.!?])"#, in: t, with: "$1")
        t = t.components(separatedBy: "\n")
            .map { replacing(#"^[\s,.;:!?]+(?=\s|$)"#, in: $0, with: "").trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
        return t
    }

    public static func capitalizeLineStarts(_ text: String) -> String {
        text.components(separatedBy: "\n").map { capitalizing($0, at: $0.startIndex) }.joined(separator: "\n")
    }

    /// True at the start of the text or of a line, and where `opensSentence` is, looking past opening
    /// quotes and brackets, and past a list marker ("-", "*" or "•" and a space) at a line start.
    static func startsSentence(after text: String) -> Bool {
        let beforeWord = dropping(isBlank, from: dropping(opens, from: dropping(isBlank, from: text[...])))
        guard let last = beforeWord.last else { return true }
        if listMarkers.contains(last) {
            let marker = beforeWord.index(before: beforeWord.endIndex)
            let next = text.index(after: marker)
            let line = dropping(isBlank, from: beforeWord[..<marker])
            if next < text.endIndex, isBlank(text[next]), line.last?.isNewline ?? true { return true }
        }
        return last.isNewline || opensSentence(after: beforeWord)
    }

    private static let listMarkers: Set<Character> = ["-", "*", "\u{2022}"]

    private static func isBlank(_ character: Character) -> Bool { character == " " || character == "\t" }

    static func opens(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return "\"'".contains(character) || [.openPunctuation, .initialPunctuation].contains(scalar.properties.generalCategory)
    }

    private static func dropping(_ matches: (Character) -> Bool, from text: Substring) -> Substring {
        text[..<(text.lastIndex(where: { !matches($0) }).map(text.index(after:)) ?? text.startIndex)]
    }

    /// True after a sentence end that is not an ellipsis or a dotted abbreviation ("a.m.", "e.g.").
    static func opensSentence(after text: Substring) -> Bool {
        let end = Array(text.reversed().drop(while: { $0 == " " || $0 == "\t" }).prefix(3))
        guard let last = end.first, "!?.".contains(last) else { return false }
        guard last == ".", end.count > 1 else { return true }
        let ellipsis = end[1] == "."
        let oneLetterAbbreviation = end.count > 2 && end[1].isLetter && end[2] == "."
        return !ellipsis && !oneLetterAbbreviation
    }

    static func capitalizingFirstCharacter(_ piece: String) -> String {
        guard let i = piece.firstIndex(where: { $0 != " " && $0 != "\t" }) else { return piece }
        return capitalizing(piece, at: i)
    }

    /// A word with a capital after its first letter ("iPhone", "macOS") is a name and keeps its case.
    private static func capitalizing(_ text: String, at i: String.Index) -> String {
        guard i < text.endIndex, text[i].isLowercase,
              !text[i...].prefix(while: { !$0.isWhitespace }).contains(where: \.isUppercase)
        else { return text }
        return text[..<i] + text[i].uppercased() + text[text.index(after: i)...]
    }

    static func replacing(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}

/// The full clean-up applied to every transcript before it is inserted.
public enum TextPipeline {
    /// The text, and what the commands did as counts; it never holds the text a command removed.
    public struct Outcome: Equatable, Sendable {
        public let text: String
        public let scratches: Int
        public let scratchesLeftAsWords: Int
        public let scratchNearMiss: Bool
        public let doubledWordsRemoved: Int

        public var scratchedToNothing: Bool { text.isEmpty && scratches > 0 }
    }

    public static func process(_ raw: String, corrections: Replacements, style: AppStyle) -> String {
        run(raw, corrections: corrections, style: style).text
    }

    /// Line breaks at either end of the result come from a spoken command.
    public static func run(_ raw: String, corrections: Replacements, style: AppStyle) -> Outcome {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let capitalizing = style.capitalizesSentenceStarts
        let spoken = TextRules.applySpokenCommands(
            TextRules.removeFillers(trimmed, capitalizingSentenceStarts: capitalizing), capitalizingSentenceStarts: capitalizing)
        let scratched = Backtrack.apply(spoken, capitalizingSentenceStarts: capitalizing)
        let corrected = TextRules.keepingEdgeBreaks(scratched.text) {
            corrections.apply($0, capitalizingSentenceStarts: capitalizing)
        }
        let destuttered = style == .terminal ? Stutters.Result(text: corrected, removed: 0) : Stutters.remove(corrected)
        return Outcome(
            text: style.finish(TextRules.keepingEdgeBreaks(destuttered.text, TextRules.normalize)),
            scratches: scratched.applied, scratchesLeftAsWords: scratched.leftAsWords,
            scratchNearMiss: scratched.applied == 0 && Backtrack.isNearMiss(scratched.text),
            doubledWordsRemoved: destuttered.removed)
    }
}
