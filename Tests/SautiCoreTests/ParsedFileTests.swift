import Foundation
import Testing
@testable import SautiCore

@Suite final class ParsedFileTests {
    private let folder: URL
    private let url: URL
    private let parses = Counter()
    private let earlier = Date(timeIntervalSince1970: 1_700_000_000)
    private let later = Date(timeIntervalSince1970: 1_700_000_100)

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "ParsedFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "corrections.txt")
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private final class Counter {
        var count = 0
    }

    private func file() -> ParsedFile<Replacements> {
        ParsedFile(url: url) { [parses] text in
            parses.count += 1
            return Replacements.parse(text)
        }
    }

    private func write(_ text: String, modified: Date) throws {
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
    }

    @Test func anUnchangedFileIsParsedOnce() throws {
        try write("dot env => .env", modified: earlier)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(parses.count == 1)
    }

    /// Same size and modification date: the cached parse is kept even though the bytes differ.
    @Test func theCacheIsKeyedOnTheFileStampNotItsBytes() throws {
        try write("dot env => .env", modified: earlier)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        try write("dot env => .ENV", modified: earlier)
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(parses.count == 1)
    }

    @Test func aNewModificationDateIsParsedAgain() throws {
        try write("dot env => .env", modified: earlier)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        try write("dot env => .ENV", modified: later)
        #expect(corrections.current().apply("dot env") == ".ENV")
        #expect(parses.count == 2)
    }

    @Test func aNewSizeIsParsedAgain() throws {
        try write("dot env => .env", modified: earlier)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        try write("dot env => the .env file", modified: earlier)
        #expect(corrections.current().apply("dot env") == "the .env file")
        #expect(parses.count == 2)
    }

    /// The link's own date and size do not change when its target is edited.
    @Test func aLinkedFileIsParsedAgainWhenItsTargetChanges() throws {
        let target = folder.appending(path: "dotfiles-corrections.txt")
        try Data("dot env => .env".utf8).write(to: target)
        try FileManager.default.setAttributes([.modificationDate: earlier], ofItemAtPath: target.path)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        try Data("dot env => the .env file".utf8).write(to: target, options: .atomic)
        try FileManager.default.setAttributes([.modificationDate: later], ofItemAtPath: target.path)
        #expect(corrections.current().apply("dot env") == "the .env file")
        #expect(parses.count == 2)
    }

    @Test func invalidateReadsAnUnchangedStampAgain() throws {
        try write("dot env => .env", modified: earlier)
        let corrections = file()
        #expect(corrections.current().apply("dot env") == ".env")
        try write("dot env => .ENV", modified: earlier)
        #expect(corrections.current().apply("dot env") == ".env")
        corrections.invalidate()
        #expect(corrections.current().apply("dot env") == ".ENV")
        #expect(parses.count == 2)
    }

    @Test func aMissingFileParsesAsEmptyUntilItAppears() throws {
        let corrections = file()
        #expect(corrections.current().entries.isEmpty)
        #expect(corrections.current().entries.isEmpty)
        #expect(parses.count == 1)
        try write("dot env => .env", modified: earlier)
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(parses.count == 2)
    }

    private final class Problems {
        var steps: [FileProblem.Step] = []
    }

    @Test func aFileThatCannotBeReadIsReportedOncePerChangeAndParsesAsEmpty() throws {
        let problems = Problems()
        let corrections = ParsedFile(url: url, parse: Replacements.parse) { problems.steps.append($0.step) }
        try Data([0xFF, 0xFE, 0x00, 0xD8]).write(to: url)
        #expect(corrections.current().entries.isEmpty)
        #expect(corrections.current().entries.isEmpty)
        #expect(problems.steps == [.read])
        try write("dot env => .env", modified: later)
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(problems.steps == [.read])
    }

    /// The caller tells the user, because every correction is off while the file cannot be read.
    @Test func aFileThatIsNotUTF8IsAReadProblemUntilItIsFixed() throws {
        let corrections = file()
        try Data("dot env => .env\ncaf\u{E9} => cafe\n".data(using: .isoLatin1)!).write(to: url)
        #expect(corrections.current().entries.isEmpty)
        #expect(corrections.readProblem?.step == .read)
        #expect(corrections.readProblem?.file == "corrections.txt")
        try write("dot env => .env", modified: later)
        #expect(corrections.current().apply("dot env") == ".env")
        #expect(corrections.readProblem == nil)
    }

    @Test func aReadableOrMissingFileHasNoReadProblem() throws {
        let corrections = file()
        _ = corrections.current()
        #expect(corrections.readProblem == nil)
        try write("dot env => .env", modified: earlier)
        _ = corrections.current()
        #expect(corrections.readProblem == nil)
    }

    @Test func aMissingFileIsNotReported() {
        let problems = Problems()
        let corrections = ParsedFile(url: url, parse: Replacements.parse) { problems.steps.append($0.step) }
        #expect(corrections.current().entries.isEmpty)
        #expect(problems.steps.isEmpty)
    }
}
