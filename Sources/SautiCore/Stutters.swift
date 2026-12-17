import Foundation

/// Removes a short word said twice by mistake ("the the build"). Each condition keeps a doubled word
/// that is meant: "Tell IT it", "an A a week", "The The", "a a.txt", "it, it", "we finished Phase I I think".
public enum Stutters {
    public struct Result: Equatable, Sendable {
        public let text: String
        public let removed: Int
    }

    static let words = ["I", "we", "she", "they", "the", "a"]

    public static func remove(_ text: String) -> Result {
        words.reduce(Result(text: text, removed: 0)) { result, word in removing(word, from: result) }
    }

    /// The first copy follows the text start, a space, a line break or an opening quote or bracket, and
    /// carries a capital only at a sentence start; each later copy is lowercase after exactly one space;
    /// one space and a letter follow the last.
    private static func removing(_ word: String, from result: Result) -> Result {
        let first = word == "I" ? word : "\(word)|\(word.capitalized)"
        let pattern = #"(?<![^ \n"'(\[{\x{201C}\x{2018}\x{AB}])("# + first + ")((?: " + word + #")+)(?= \p{L})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let ns = result.text as NSString
        let doubles = regex.matches(in: result.text, range: NSRange(location: 0, length: ns.length)).filter {
            let before = ns.substring(to: $0.range.location)
            return TextRules.startsSentence(after: before)
                || ns.substring(with: $0.range(at: 1)) == word && !(word == "I" && endsInCapitalisedWord(before))
        }
        guard !doubles.isEmpty else { return result }
        let text = doubles.reversed().reduce(ns) { text, double in
            text.replacingCharacters(in: double.range(at: 2), with: "") as NSString
        }
        let removed = doubles.map { $0.range(at: 2).length / (word.utf16.count + 1) }.reduce(0, +)
        return Result(text: text as String, removed: result.removed + removed)
    }

    /// A capitalised word that does not open a sentence, then one space: an "I" after it may be a numeral.
    private static func endsInCapitalisedWord(_ text: String) -> Bool {
        guard text.hasSuffix(" ") else { return false }
        let head = text.dropLast()
        let word = head.reversed().prefix(while: \.isLetter)
        guard let initial = word.last, initial.isUppercase else { return false }
        return !TextRules.startsSentence(after: String(head.dropLast(word.count)))
    }
}
