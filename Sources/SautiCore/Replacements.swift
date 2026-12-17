import Foundation

/// The user's corrections: spoken forms that should be written another way.
public struct Replacements: Sendable {
    public struct Entry: Sendable, Equatable {
        public var spoken: [String]
        public var written: String

        public init(spoken: [String], written: String) {
            self.spoken = spoken
            self.written = written
        }
    }

    public let entries: [Entry]
    private let regex: NSRegularExpression?
    private let writtenForGroup: [String]

    /// A spoken form given again, in any case or spacing, belongs to the later entry only.
    public init(_ entries: [Entry]) {
        self.entries = Self.laterEntriesWin(entries)
        let alternatives = self.entries
            .flatMap { e in e.spoken.map { (spoken: $0, written: e.written) } }
            .filter { !Self.pattern(for: $0.spoken).isEmpty }
            .sorted { $0.spoken.count > $1.spoken.count }
        writtenForGroup = alternatives.map(\.written)
        let body = alternatives.map { "(" + Self.pattern(for: $0.spoken) + ")" }.joined(separator: "|")
        regex = body.isEmpty ? nil : try? NSRegularExpression(pattern: "(?<![\\w])(?:\(body))(?![\\w])", options: [.caseInsensitive])
    }

    /// Lines of `spoken, other spoken => written`. Blank lines and lines starting with # are ignored.
    public static func parse(_ text: String) -> Replacements {
        Replacements(text.components(separatedBy: .newlines).compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), let arrow = trimmed.range(of: "=>") else { return nil }
            let spoken = trimmed[..<arrow.lowerBound].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let written = trimmed[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
            return written.isEmpty || spoken.isEmpty ? nil : Entry(spoken: spoken, written: written)
        })
    }

    /// Every written form, once each, to bias recognition towards.
    public var vocabulary: [String] {
        entries.map(\.written).reduce(into: []) { list, word in
            if !list.contains(word) { list.append(word) }
        }
    }

    public func apply(_ text: String, capitalizingSentenceStarts capitalizing: Bool = true) -> String {
        guard let regex else { return text }
        let ns = text.precomposedStringWithCanonicalMapping as NSString
        let matches = regex.matches(in: ns as String, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = ""
        var cursor = 0
        for match in matches {
            guard let group = (1..<match.numberOfRanges).first(where: { match.range(at: $0).location != NSNotFound }) else { continue }
            out += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let written = writtenForGroup[group - 1]
            out += capitalizing ? Self.written(written, replacing: ns.substring(with: match.range), after: out) : written
            cursor = match.range.location + match.range.length
        }
        return out + ns.substring(from: cursor)
    }

    /// A written form in lower case takes the capital the engine gave a sentence or line start,
    /// as the word after a removed filler does. Any other written form is written as it is.
    private static func written(_ written: String, replacing matched: String, after text: String) -> String {
        guard matched.first?.isUppercase == true, let first = written.first, first.isLowercase,
              written == written.lowercased(), TextRules.startsSentence(after: text)
        else { return written }
        return first.uppercased() + written.dropFirst()
    }

    private static func laterEntriesWin(_ entries: [Entry]) -> [Entry] {
        var taken = Set<String>()
        return entries.reversed().compactMap { entry in
            let spoken = entry.spoken.filter { taken.insert(key(for: $0)).inserted }
            return spoken.isEmpty ? nil : Entry(spoken: spoken, written: entry.written)
        }.reversed()
    }

    /// Two spoken forms with the same key match the same text.
    private static func key(for spoken: String) -> String {
        words(in: spoken).map { word in String(word.map { apostrophes.contains($0) ? "'" : $0 }) }
            .joined(separator: " ").lowercased()
    }

    private static let apostrophes: Set<Character> = ["'", "\u{2018}", "\u{2019}"]

    /// In the text, spaces, tabs and hyphens separate spoken words, but a line break does not.
    /// Any apostrophe matches any other, so smart quotes in the corrections file still match.
    private static func pattern(for spoken: String) -> String {
        words(in: spoken)
            .map { word in word.map(characterPattern).joined() }
            .joined(separator: "[ \\t\\-]+")
    }

    /// In the file, any kind of space or a hyphen separates spoken words. Accents compare composed,
    /// as the text is.
    private static func words(in spoken: String) -> [Substring] {
        spoken.precomposedStringWithCanonicalMapping.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
    }

    private static func characterPattern(_ c: Character) -> String {
        apostrophes.contains(c) ? "['\u{2018}\u{2019}]" : NSRegularExpression.escapedPattern(for: String(c))
    }
}
