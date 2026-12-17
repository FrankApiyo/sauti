import Foundation
import Testing
@testable import SautiCore

@Suite final class TextFileTests {
    private let folder: URL
    private let url: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "TextFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "vocabulary.txt")
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func aReadableFileGivesItsText() throws {
        try Data("Sauti\n".utf8).write(to: url)
        #expect(try TextFile.read(url) == "Sauti\n")
    }

    @Test func aMissingFileIsEmptyText() throws {
        #expect(try TextFile.read(url) == "")
    }

    @Test func aFileThatCannotBeOpenedIsAReadFailure() throws {
        try Data("Sauti".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        let problem = #expect(throws: FileProblem.self) { try TextFile.read(url) }
        #expect(problem?.step == .read)
        #expect(problem?.file == "vocabulary.txt")
    }

    /// ASCII text in UTF-16 with no byte-order mark is valid UTF-8 with a NUL after each letter.
    @Test(arguments: [String.Encoding.utf16LittleEndian, .utf16BigEndian])
    func aUTF16FileWithoutAMarkIsAReadFailure(encoding: String.Encoding) throws {
        let data = try #require("ripgrep\n".data(using: encoding))
        #expect(data.first != 0xFF && data.first != 0xFE)
        try data.write(to: url)
        let problem = #expect(throws: FileProblem.self) { try TextFile.read(url) }
        #expect(problem?.step == .read)
    }

    @Test func aFileThatIsNotUTF8IsAReadFailure() throws {
        try Data([0xFF, 0xFE, 0x00, 0xD8]).write(to: url)
        let problem = #expect(throws: FileProblem.self) { try TextFile.read(url) }
        #expect(problem?.step == .read)
    }
}
