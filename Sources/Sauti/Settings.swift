import Foundation
import SautiCore

/// Settings, the word list and the corrections live as plain files in Application Support
/// so they can be edited in any text editor.
@MainActor
final class SettingsStore {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/Sauti")

    private let settingsFile: SettingsFile
    let vocabularyURL = directory.appending(path: "vocabulary.txt")
    let correctionsURL = directory.appending(path: "corrections.txt")
    let historyURL = directory.appending(path: "history.json")
    private lazy var parsedVocabulary = ParsedFile(url: vocabularyURL, parse: { $0 }, report: Log.files.problem)
    private lazy var parsedCorrections = ParsedFile(
        url: correctionsURL, parse: Replacements.parse, report: Log.files.problem)

    var settings: Settings { settingsFile.settings }
    /// Shown from launch until a menu change saves over settings.json.
    var readProblemNotice: String? {
        settingsFile.problem.map { _ in
            "settings.json could not be read: settings are at defaults and history is off. "
                + (settingsFile.keptCopy ? "A copy is in settings.json.bad; any" : "Any")
                + " menu change saves over it."
        }
    }
    /// Why vocabulary.txt could not be read at the last `vocabulary()`, which then used no terms from it.
    var vocabularyReadProblem: FileProblem? { parsedVocabulary.readProblem }
    /// Why corrections.txt could not be read at the last `corrections()` or `vocabulary()`, which
    /// then used no corrections.
    var correctionsReadProblem: FileProblem? { parsedCorrections.readProblem }

    init() {
        do {
            try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        } catch {
            Log.files.problem(FileProblem(.createFolder, Self.directory, error))
        }
        settingsFile = SettingsFile(url: Self.directory.appending(path: "settings.json"), report: Log.files.problem)
        writeIfMissing(vocabularyURL, DefaultLists.vocabulary)
        writeIfMissing(correctionsURL, DefaultLists.corrections)
    }

    /// False when the change could not be written; it still applies until quit.
    func update(_ change: (inout Settings) -> Void) -> Bool {
        do {
            try settingsFile.update(change)
            return true
        } catch {
            Log.files.problem(error)
            return false
        }
    }

    func vocabulary() -> [String] {
        WordListFile.terms(from: parsedVocabulary.current(), corrections: corrections())
    }

    func corrections() -> Replacements {
        parsedCorrections.current()
    }

    /// Reads both files again at the next use, even when an edit kept their date and size.
    func reloadCorrections() {
        parsedVocabulary.invalidate()
        parsedCorrections.invalidate()
    }

    private func writeIfMissing(_ url: URL, _ text: String) {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            Log.files.problem(FileProblem(.write, url, error))
        }
    }
}
