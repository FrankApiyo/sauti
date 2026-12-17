import Foundation

/// The terms to boost: the lines of vocabulary.txt, then the written forms of the corrections.
public enum WordListFile {
    /// The speech engine's word spotter skips shorter terms (FluidAudio's default `minTermLength`).
    public static let minimumTermLength = 3

    public static func terms(from text: String, corrections: Replacements) -> [String] {
        let words = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        let all = (words + corrections.vocabulary).filter { $0.count >= minimumTermLength }
        return Array(NSOrderedSet(array: all)) as? [String] ?? all
    }
}
