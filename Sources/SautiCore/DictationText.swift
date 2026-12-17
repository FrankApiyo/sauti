import Foundation

/// How a dictation's text is named where it is not pasted: a "Recent" row, or a notice when
/// nothing is left to paste.
public enum DictationText {
    public static let noWordsNotice = "No words recognised"
    public static let terminalLineBreakNotice = "Line breaks are not typed in a terminal"
    public static let scratchedToNothingNotice = "Scratched: nothing to paste"

    /// One line of at most 60 characters.
    public static func recentTitle(_ text: String) -> String {
        let line = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return "(line break)" }
        return line.count > 60 ? String(line.prefix(60)) + "…" : line
    }

    /// For a dictation whose text came out empty: in a terminal, spoken line breaks are dropped.
    public static func emptyNotice(raw: String, corrections: Replacements) -> String {
        TextPipeline.process(raw, corrections: corrections, style: .prose).isEmpty
            ? noWordsNotice : terminalLineBreakNotice
    }

    public static func emptyNotice(for outcome: TextPipeline.Outcome, raw: String, corrections: Replacements) -> String {
        outcome.scratchedToNothing ? scratchedToNothingNotice : emptyNotice(raw: raw, corrections: corrections)
    }

    /// Names no dictated text, so a removal is seen without the pill showing what was said.
    public static func scratchNotice(removed: Int) -> String {
        "Scratch that: removed " + (removed == 1 ? "one sentence" : "\(removed) sentences")
    }
}
