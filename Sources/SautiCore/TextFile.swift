import Foundation

public enum TextFile {
    /// A file that is not there is empty text; one that cannot be opened or is not UTF-8 is a failure.
    /// Text with a NUL counts as not UTF-8: it is UTF-16 saved without a byte-order mark.
    public static func read(_ url: URL) throws(FileProblem) -> String {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            guard FileProblem.isMissingFile(error) else { throw FileProblem(.read, url, error) }
            return ""
        }
        guard !text.contains("\0") else {
            throw FileProblem(.read, url, CocoaError(.fileReadInapplicableStringEncoding))
        }
        return text
    }
}
