import Foundation

public struct HistoryItem: Codable, Equatable, Sendable {
    public var date: Date
    public var text: String

    public init(date: Date, text: String) {
        self.date = date
        self.text = text
    }
}

/// The last few transcripts, kept on this Mac only, for "paste last" and re-copying.
/// Only transcripts dictated while `persist` is on are ever written. history.json is deleted only
/// when `persist` is turned off or the history is cleared; a load that moves an unreadable
/// history.json aside replaces an older history.json.bad.
public final class History {
    private struct Entry {
        var item: HistoryItem
        var savable: Bool
    }

    private let url: URL
    private let badURL: URL
    private let report: (FileProblem) -> Void
    private let limit = 20
    private var entries: [Entry] = []
    /// The last file step that failed; a later load, save or delete that succeeds clears it.
    public private(set) var problem: FileProblem? {
        didSet { if let problem { report(problem) } }
    }

    public var persist: Bool {
        didSet {
            guard persist != oldValue else { return }
            if persist {
                load()
            } else {
                entries = entries.map { Entry(item: $0.item, savable: false) }
                deleteFiles()
            }
        }
    }

    /// Each file step that fails is passed to `report`.
    public init(url: URL, persist: Bool, report: @escaping (FileProblem) -> Void = { _ in }) {
        self.url = url
        badURL = url.appendingPathExtension("bad")
        self.report = report
        self.persist = persist
        if persist { load() }
    }

    public var items: [HistoryItem] { entries.map(\.item) }

    public var last: HistoryItem? { entries.first?.item }

    public var hasAnythingToClear: Bool {
        !entries.isEmpty || Self.exists(url) || Self.exists(badURL)
    }

    public func add(_ text: String) {
        let entry = Entry(item: HistoryItem(date: Date(), text: text), savable: persist)
        entries = Array(([entry] + entries).prefix(limit))
        save()
    }

    public func clear() {
        entries = []
        deleteFiles()
    }

    /// Transcripts from this session stay ahead of the saved ones. A file that cannot be read is
    /// moved to `<name>.bad`, so the next save does not overwrite the transcripts in it.
    private func load() {
        problem = nil
        guard Self.exists(url) else { return }
        do {
            let saved = try decodeSaved().map { Entry(item: $0, savable: true) }
            entries = Array((entries + saved).prefix(limit))
            Self.excludeFromBackup(url)
        } catch {
            problem = error
            try? FileManager.default.removeItem(at: badURL)
            try? FileManager.default.moveItem(at: url, to: badURL)
            Self.excludeFromBackup(badURL)
        }
    }

    private func decodeSaved() throws(FileProblem) -> [HistoryItem] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw FileProblem(.read, url, error)
        }
        do {
            return try JSONDecoder().decode([HistoryItem].self, from: data)
        } catch {
            throw FileProblem(.decode, url, error)
        }
    }

    private func save() {
        guard persist else { return }
        let savable = entries.filter(\.savable).map(\.item)
        do {
            try JSONEncoder().encode(savable).write(to: url, options: .atomic)
            problem = nil
            Self.excludeFromBackup(url)
        } catch {
            problem = FileProblem(.write, url, error)
        }
    }

    private func deleteFiles() {
        problem = nil
        for file in [url, badURL] {
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                if !FileProblem.isMissingFile(error) { problem = FileProblem(.delete, file, error) }
            }
        }
    }

    /// Deleting the file cannot reach a backup. A save replaces the file and loses the mark.
    private static func excludeFromBackup(_ file: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = URL(fileURLWithPath: file.path)
        try? marked.setResourceValues(values)
    }

    private static func exists(_ file: URL) -> Bool {
        FileManager.default.fileExists(atPath: file.path)
    }
}
