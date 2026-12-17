import Foundation
import Testing
@testable import SautiCore

@Suite final class HistoryTests {
    private let folder: URL
    private let url: URL
    private var bad: URL { folder.appending(path: "history.json.bad") }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "HistoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "history.json")
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }

    private final class Problems {
        var steps: [FileProblem.Step] = []
        var files: [String] = []
    }

    private let problems = Problems()

    private func makeHistory(persist: Bool) -> History {
        History(url: url, persist: persist) { [problems] in
            problems.steps.append($0.step)
            problems.files.append($0.file)
        }
    }

    /// Files in the folder can still be read, but none can be created, replaced or removed.
    private func lockFolder() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    }

    private func unlockFolder() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }

    private func exists(_ target: URL) -> Bool {
        FileManager.default.fileExists(atPath: target.path)
    }

    private func write(_ text: String, to target: URL) throws {
        try Data(text.utf8).write(to: target)
    }

    private func contents(_ target: URL) throws -> String {
        try String(contentsOf: target, encoding: .utf8)
    }

    private func savedTexts() throws -> [String] {
        try JSONDecoder().decode([HistoryItem].self, from: Data(contentsOf: url)).map(\.text)
    }

    @Test func keptTranscriptsLoadAgainNewestFirst() throws {
        let history = History(url: url, persist: true)
        history.add("first")
        history.add("second")
        #expect(try savedTexts() == ["second", "first"])
        #expect(History(url: url, persist: true).items.map(\.text) == ["second", "first"])
    }

    @Test func onlyTheNewestTwentyAreKept() throws {
        let history = History(url: url, persist: true)
        for n in 1...25 { history.add("t\(n)") }
        #expect(history.items.count == 20)
        #expect(history.last?.text == "t25")
        #expect(try savedTexts() == (6...25).reversed().map { "t\($0)" })
    }

    /// A file edited by hand can hold more than the cap; the first twenty, the newest, are kept.
    @Test func aFileWithMoreThanTwentyItemsLoadsTheFirstTwenty() throws {
        let items = (1...25).map { HistoryItem(date: Date(timeIntervalSince1970: Double($0)), text: "t\($0)") }
        try JSONEncoder().encode(items).write(to: url)
        let history = History(url: url, persist: true)
        #expect(history.items.map(\.text) == (1...20).map { "t\($0)" })
    }

    @Test func withHistoryOffNewTranscriptsStayInMemoryOnly() {
        let history = History(url: url, persist: false)
        history.add("private")
        #expect(history.last?.text == "private")
        #expect(!exists(url))
    }

    @Test func settingHistoryOnWhenItIsAlreadyOnKeepsTheSavedTranscripts() throws {
        let history = History(url: url, persist: true)
        history.add("first")
        history.persist = true
        history.add("second")
        #expect(try savedTexts() == ["second", "first"])
    }

    @Test func turningHistoryOffDeletesBothFilesAtOnceAndKeepsPasteLast() throws {
        let history = History(url: url, persist: true)
        history.add("private")
        try write("[broken", to: bad)
        history.persist = false
        #expect(!exists(url))
        #expect(!exists(bad))
        #expect(history.last?.text == "private")
    }

    @Test func transcriptsDeletedByTurningHistoryOffAreNotWrittenAgainWhenItIsTurnedOn() throws {
        let history = History(url: url, persist: true)
        history.add("old")
        history.persist = false
        history.persist = true
        history.add("new")
        #expect(try savedTexts() == ["new"])
    }

    /// Only turning Keep history off or Clear history deletes; a launch with it off leaves the files.
    @Test func startingWithHistoryOffLeavesTheFilesAlone() throws {
        History(url: url, persist: true).add("kept")
        try write("[broken", to: bad)
        let history = History(url: url, persist: false)
        history.add("dictated this session")
        #expect(history.items.map(\.text) == ["dictated this session"])
        #expect(try savedTexts() == ["kept"])
        #expect(try contents(bad) == "[broken")
        #expect(history.hasAnythingToClear)
    }

    @Test func turningHistoryOnMidSessionLoadsTheSavedTranscriptsAfterTheSessionsOwn() throws {
        History(url: url, persist: true).add("kept")
        let history = History(url: url, persist: false)
        history.add("secret")
        history.persist = true
        #expect(history.items.map(\.text) == ["secret", "kept"])
        history.add("new")
        #expect(try savedTexts() == ["new", "kept"])
    }

    /// Control+Command+V and "Recent" read `last` and `items`, so the session's own dictations stay.
    @Test func turningHistoryOnMidSessionWithTwentySavedKeepsTheSessionsNewest() throws {
        let saved = History(url: url, persist: true)
        for n in 1...20 { saved.add("old\(n)") }
        let history = History(url: url, persist: false)
        for n in 1...5 { history.add("session\(n)") }
        history.persist = true
        #expect(history.last?.text == "session5")
        #expect(history.items.count == 20)
        history.add("new")
        #expect(try savedTexts() == ["new"] + (7...20).reversed().map { "old\($0)" })
    }

    @Test func clearEmptiesMemoryAndBothFiles() throws {
        let history = History(url: url, persist: true)
        history.add("private")
        try write("[broken", to: bad)
        #expect(history.hasAnythingToClear)
        history.clear()
        #expect(history.items.isEmpty)
        #expect(!exists(url))
        #expect(!exists(bad))
        #expect(!history.hasAnythingToClear)
    }

    // A file that cannot be read is moved aside, and every failed step sets `problem`.

    /// One case per way the file can fail to decode: broken JSON, a bad field, another JSON type.
    @Test(arguments: [
        #"[{"date":1,"text":"a"},"#,
        #"[{"date":1,"text":"a"},{"date":"yesterday","text":"b"}]"#,
        #"{"text":"a"}"#,
    ])
    func aFileThatDoesNotDecodeIsMovedAsideBeforeStartingEmpty(text: String) throws {
        try write(text, to: url)
        let history = makeHistory(persist: true)
        #expect(history.items.isEmpty)
        #expect(history.problem?.step == .decode)
        #expect(problems.steps == [.decode])
        #expect(try contents(bad) == text)
        history.add("new")
        #expect(try savedTexts() == ["new"])
        #expect(try contents(bad) == text)
        #expect(history.problem == nil)
    }

    /// Recent shows nothing, and the transcripts in history.json.bad can still be deleted from the menu.
    @Test func clearIsOfferedWhenOnlyTheMovedAsideFileIsLeft() throws {
        try write("[broken", to: url)
        let history = makeHistory(persist: true)
        #expect(history.items.isEmpty)
        #expect(!exists(url))
        #expect(exists(bad))
        #expect(history.hasAnythingToClear)
        history.clear()
        #expect(!exists(bad))
        #expect(!history.hasAnythingToClear)
    }

    @Test func aFileThatCannotBeOpenedIsMovedAsideAndNotOverwritten() throws {
        History(url: url, persist: true).add("kept")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        let history = makeHistory(persist: true)
        #expect(history.problem?.step == .read)
        history.add("new")
        #expect(try savedTexts() == ["new"])
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: bad.path)
        #expect(try JSONDecoder().decode([HistoryItem].self, from: Data(contentsOf: bad)).map(\.text) == ["kept"])
    }

    @Test func aNewerUnreadableFileReplacesAnOlderCopy() throws {
        try write("old", to: bad)
        try write("[broken", to: url)
        _ = History(url: url, persist: true)
        #expect(try contents(bad) == "[broken")
    }

    @Test func aSaveThatFailsSetsTheProblemUntilASaveSucceeds() throws {
        let history = makeHistory(persist: true)
        history.add("first")
        try lockFolder()
        history.add("second")
        #expect(history.last?.text == "second")
        #expect(history.problem?.step == .write)
        #expect(problems.files == ["history.json"])
        try unlockFolder()
        history.add("third")
        #expect(history.problem == nil)
        #expect(try savedTexts() == ["third", "second", "first"])
    }

    /// One case per way the user deletes. Clear history stays on offer while a file stays.
    @Test(arguments: ["turn off", "clear"])
    func aDeleteThatFailsSetsTheProblemUntilADeleteSucceeds(caller: String) throws {
        let history = makeHistory(persist: true)
        history.add("private")
        try lockFolder()
        if caller == "turn off" { history.persist = false } else { history.clear() }
        #expect(exists(url))
        #expect(history.problem?.step == .delete)
        #expect(history.hasAnythingToClear)
        try unlockFolder()
        history.clear()
        #expect(!exists(url))
        #expect(history.problem == nil)
    }

    @Test func stepsThatSucceedOrFindNoFileReportNothing() throws {
        let history = makeHistory(persist: false)
        history.persist = true
        history.add("kept")
        _ = makeHistory(persist: true)
        history.clear()
        history.clear()
        history.persist = false
        #expect(!exists(url))
        #expect(problems.steps.isEmpty)
        #expect(history.problem == nil)
    }

    // Clearing history cannot reach a backup, so transcripts are kept out of backups.

    /// A fresh URL each time, because a URL caches the resource values it has read.
    private func isExcludedFromBackup(_ target: URL) throws -> Bool {
        try URL(fileURLWithPath: target.path).resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup == true
    }

    /// Each save replaces the file, so each one must exclude it again.
    @Test func everySavedFileIsExcludedFromBackups() throws {
        let history = History(url: url, persist: true)
        history.add("first")
        #expect(try isExcludedFromBackup(url))
        history.add("second")
        #expect(try isExcludedFromBackup(url))
    }

    @Test func anExistingFileIsExcludedFromBackupsWhenLoaded() throws {
        try JSONEncoder().encode([HistoryItem(date: Date(), text: "old")]).write(to: url)
        #expect(try !isExcludedFromBackup(url))
        _ = History(url: url, persist: true)
        #expect(try isExcludedFromBackup(url))
    }

    @Test func aFileMovedAsideIsExcludedFromBackups() throws {
        try write("[broken", to: url)
        #expect(try !isExcludedFromBackup(url))
        _ = History(url: url, persist: true)
        #expect(try isExcludedFromBackup(bad))
    }
}
