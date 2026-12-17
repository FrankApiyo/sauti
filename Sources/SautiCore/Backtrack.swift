import Foundation

/// "scratch that" (or "no, scratch that") said as a sentence by itself removes the sentence before it
/// in the same dictation. A missed command stays visible as words while a false one deletes silently,
/// so wherever the shape is in doubt the words stay.
public enum Backtrack {
    public struct Result: Equatable, Sendable {
        public let text: String
        /// Commands that removed a sentence or a line break; commands in a row count once.
        public let applied: Int
        /// Commands with nothing before them in the dictation, which stay as words.
        public let leftAsWords: Int
    }

    /// The command and its mark: ".", "!" or "," then whitespace, or no mark before a line break or the end.
    private static let command = #"(?:\bno,?[ \t]+)?\bscratch[ \t]+that(?:[.!,](?=\s|$)|[ \t]*(?=\n|$))"#
    private static let nearMiss = #"(?i),[ \t]*(?:scratch[ \t]+that(?:[,.!]|[ \t]*(?:\n|$))|no[ \t]+wait,)"#
    private static let titles: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "hon", "gov", "sen", "rev", "fr", "capt", "col", "lt", "sgt", "maj", "mt",
    ]
    /// Forms that end a sentence as often as they sit inside one: where one may end the sentence, the words stay.
    private static let unclear: Set<String> = [
        "etc", "st", "rep", "gen", "est", "approx", "vs", "dept", "univ", "inc", "ltd", "co", "corp", "jr", "sr", "ave", "rd",
        "blvd",
    ]
    /// Forms that end a sentence ("Bring the fig.") except before a number ("Fig. 3").
    private static let beforeNumbers: Set<String> = ["fig", "vol", "ch", "p", "pp", "para"]
    /// Forms that may or may not end a sentence before a number ("No. 3", "I said no. 3 came.").
    private static let unclearBeforeNumbers: Set<String> = ["no", "art", "sec"]

    public static func apply(_ text: String, capitalizingSentenceStarts capitalizing: Bool = true) -> Result {
        guard let first = try? NSRegularExpression(pattern: command, options: .caseInsensitive),
              let next = try? NSRegularExpression(pattern: #"[ \t]+"# + command, options: .caseInsensitive)
        else { return Result(text: text, applied: 0, leftAsWords: 0) }
        var result = Result(text: text, applied: 0, leftAsWords: 0)
        var from = 0
        while let match = first.firstMatch(in: result.text, range: NSRange(from..<result.text.utf16.count)) {
            let end = runEnd(after: NSMaxRange(match.range), in: result.text, next)
            switch cut(before: match.range.location, in: result.text) {
            case .insideSentence:
                from = NSMaxRange(match.range)
            case .unclear:
                from = end
            case .nothingBefore:
                result = Result(text: result.text, applied: result.applied, leftAsWords: result.leftAsWords + 1)
                from = end
            case .from(let start, let opensSentence):
                let (text, resume) = removing(start..<end, from: result.text, capitalizing: capitalizing && opensSentence)
                result = Result(text: text, applied: result.applied + 1, leftAsWords: result.leftAsWords)
                from = resume
            }
        }
        return result
    }

    /// True when "scratch that" follows a comma and ends a clause, or ", no wait," appears.
    public static func isNearMiss(_ text: String) -> Bool {
        text.range(of: nearMiss, options: .regularExpression) != nil
    }

    private static func runEnd(after end: Int, in text: String, _ next: NSRegularExpression) -> Int {
        let range = NSRange(end..<text.utf16.count)
        guard let more = next.firstMatch(in: text, options: .anchored, range: range) else { return end }
        return runEnd(after: NSMaxRange(more.range), in: text, next)
    }

    private enum Cut {
        case insideSentence, nothingBefore, unclear
        /// A UTF-16 offset; after a line break that the command removes, the rest may not open a sentence.
        case from(Int, opensSentence: Bool)
    }

    private static func cut(before location: Int, in text: String) -> Cut {
        let unit = String.Index(utf16Offset: location, in: text)
        let before = text[..<unit]
        let kept = before[..<(before.lastIndex { !isBlank($0) }.map(before.index(after:)) ?? before.startIndex)]
        guard let stop = kept.indices.last else { return .nothingBefore }
        if kept[stop].isNewline {
            let line = kept[..<(kept.lastIndex { !$0.isNewline && !isBlank($0) }.map(kept.index(after:)) ?? kept.startIndex)]
            return .from(line.endIndex.utf16Offset(in: text), opensSentence: TextRules.startsSentence(after: String(line)))
        }
        guard kept.endIndex < before.endIndex, self.stop(kept, next: text[unit]) == .end else { return .insideSentence }
        let lineStart = kept.lastIndex(where: \.isNewline).map(text.index(after:)) ?? text.startIndex
        switch text[lineStart..<stop].indices.reversed().lazy.compactMap({ boundary(after: $0, in: text) }).first {
        case .unclear?: return .unclear
        case .start(let word)?: return .from(word.utf16Offset(in: text), opensSentence: true)
        case nil: return .from(lineStart.utf16Offset(in: text), opensSentence: true)
        }
    }

    private static func isBlank(_ character: Character) -> Bool { character == " " || character == "\t" }

    private enum Boundary {
        case start(String.Index), unclear
    }

    /// The first word of the next sentence when the character at `index` ends one or may end one.
    private static func boundary(after index: String.Index, in text: String) -> Boundary? {
        let afterStop = text.index(after: index)
        guard let word = text[afterStop...].firstIndex(where: { !isBlank($0) }), word > afterStop else { return nil }
        switch stop(text[...index], next: text[word]) {
        case .end: return .start(word)
        case .unclear: return .unclear
        case .inside: return nil
        }
    }

    private enum Stop {
        case end, inside, unclear
    }

    /// A stop before a capital, digit or opening quote ends a sentence unless it is an ellipsis, a dotted
    /// abbreviation or a capitalised title; after a lowercase title ("the rev.") or an abbreviation that ends
    /// sentences as often as not, it is unclear.
    private static func stop(_ text: Substring, next: Character) -> Stop {
        guard next.isUppercase || next.isNumber || TextRules.opens(next), let mark = text.last else { return .inside }
        if mark == "\u{2026}" { return .end }
        guard TextRules.opensSentence(after: text) else { return .inside }
        let letters = text.dropLast().reversed().prefix(while: \.isLetter)
        let wholeWord = text.dropLast(letters.count + 1).last.map { !$0.isNumber } ?? true
        guard mark == ".", wholeWord else { return .end }
        let word = String(letters.reversed()).lowercased()
        if titles.contains(word) || next.isNumber && beforeNumbers.contains(word) {
            return letters.last?.isUppercase == true ? .inside : .unclear
        }
        if unclear.contains(word) || next.isNumber && unclearBeforeNumbers.contains(word) { return .unclear }
        return .end
    }

    /// The text without `range`, with one space or none at the join, and where the rest resumes.
    private static func removing(_ range: Range<Int>, from text: String, capitalizing: Bool) -> (String, Int) {
        let ns = text as NSString
        let prefix = ns.substring(to: range.lowerBound).replacingOccurrences(
            of: #"[ \t]+$"#, with: "", options: .regularExpression)
        let rest = ns.substring(from: range.upperBound).replacingOccurrences(
            of: #"^[ \t]+"#, with: "", options: .regularExpression)
        let joins = !(prefix.last?.isNewline ?? true) && !(rest.first?.isNewline ?? true)
        let head = prefix + (joins ? " " : "")
        return (head + (capitalizing ? TextRules.capitalizingFirstCharacter(rest) : rest), head.utf16.count)
    }
}
