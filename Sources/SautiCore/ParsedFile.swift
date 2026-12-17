import Foundation

/// A text file's parsed contents. The file is read and parsed again only when its modification
/// date or size changes (for a link, its target's), or after `invalidate()`. A missing or
/// unreadable file parses as empty text, and a file that cannot be read is passed to `report`
/// each time it is read and kept as `readProblem` until a read succeeds.
public final class ParsedFile<Value> {
    private struct Stamp: Equatable {
        let modified: Date?
        let size: Int?
    }

    private let url: URL
    private let parse: (String) -> Value
    private let report: (FileProblem) -> Void
    private var cached: (stamp: Stamp, value: Value)?
    /// Why the last read of the file failed; nil after a read that succeeds or finds no file.
    public private(set) var readProblem: FileProblem?

    public init(
        url: URL, parse: @escaping (String) -> Value, report: @escaping (FileProblem) -> Void = { _ in }
    ) {
        self.url = url
        self.parse = parse
        self.report = report
    }

    public func current() -> Value {
        let stamp = currentStamp()
        if let cached, cached.stamp == stamp { return cached.value }
        let value = parse(read())
        cached = (stamp, value)
        return value
    }

    public func invalidate() {
        cached = nil
    }

    private func currentStamp() -> Stamp {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path)
        return Stamp(modified: attributes?[.modificationDate] as? Date, size: (attributes?[.size] as? NSNumber)?.intValue)
    }

    private func read() -> String {
        do {
            let text = try TextFile.read(url)
            readProblem = nil
            return text
        } catch {
            readProblem = error
            report(error)
            return ""
        }
    }
}
