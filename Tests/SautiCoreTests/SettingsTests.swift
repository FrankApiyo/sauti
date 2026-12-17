import Foundation
import Testing
@testable import SautiCore

@Suite struct SettingsDecodingTests {
    private func decode(_ json: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    @Test func aMissingKeyTakesItsDefaultAndKeepsTheOthers() throws {
        let settings = try decode(#"{"trigger":"rightOption","sounds":false}"#)
        #expect(settings == Settings(trigger: .rightOption, sounds: false))
    }

    @Test func aFileWithOnlyTheHistoryOptOutKeepsHistoryOff() throws {
        let settings = try decode(#"{"keepHistory":false}"#)
        #expect(settings == Settings(keepHistory: false))
    }

    @Test func anUnknownTriggerFallsBackToFnAndKeepsTheOtherKeys() throws {
        let settings = try decode(#"{"trigger":"bogus","keepHistory":false,"sounds":false}"#)
        #expect(settings == Settings(trigger: .fn, sounds: false, keepHistory: false))
    }

    @Test func aMistypedSwitchTakesItsDefaultAndKeepsTheOthers() throws {
        let settings = try decode(#"{"preferBuiltInMic":false,"sounds":0}"#)
        #expect(settings == Settings(preferBuiltInMic: false))
    }

    /// keepHistory is a privacy opt-out: a value that is there but cannot be read turns history off.
    @Test(arguments: [#"{"keepHistory":"no"}"#, #"{"keepHistory":null}"#, #"{"keepHistory":0}"#])
    func anUnreadableKeepHistoryValueTurnsHistoryOff(json: String) throws {
        #expect(try decode(json).keepHistory == false)
    }

    @Test func anEmptyObjectGivesTheDefaults() throws {
        #expect(try decode("{}") == Settings())
    }

    @Test func unknownKeysAreIgnored() throws {
        #expect(try decode(#"{"language":"sw","sounds":false}"#) == Settings(sounds: false))
    }

    @Test(arguments: [#"{"sounds":false}"#, #"{"sounds":false,"tipsShown":3}"#, #"{"sounds":false,"tipsShown":"ready"}"#])
    func aMissingOrMistypedTipListIsEmptyAndKeepsTheOthers(json: String) throws {
        #expect(try decode(json) == Settings(sounds: false))
    }

    @Test func tipIdsThisBuildDoesNotKnowSurviveARoundTrip() throws {
        let settings = try decode(#"{"tipsShown":["ready","from-a-later-build"]}"#)
        #expect(settings.tipsShown == ["ready", "from-a-later-build"])
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: data).tipsShown == ["ready", "from-a-later-build"])
    }

    @Test func everySettingSurvivesARoundTrip() throws {
        let settings = Settings(
            trigger: .rightCommand, sounds: false, preferBuiltInMic: false, keepHistory: false, tipsShown: ["ready"])
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: data) == settings)
    }
}

@Suite final class SettingsFileTests {
    private let folder: URL
    private let url: URL
    private var bad: URL { folder.appending(path: "settings.json.bad") }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "SettingsFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appending(path: "settings.json")
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Files in the folder can still be read, but none can be created, replaced or removed.
    private func lockFolder() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    }

    private func loadReporting() -> (file: SettingsFile, problems: [FileProblem]) {
        var problems: [FileProblem] = []
        let file = SettingsFile(url: url) { problems.append($0) }
        return (file, problems)
    }

    private func write(_ text: String, to target: URL? = nil) throws {
        try Data(text.utf8).write(to: target ?? url)
    }

    private func contents(_ target: URL) throws -> String {
        try String(contentsOf: target, encoding: .utf8)
    }

    private func exists(_ target: URL) -> Bool {
        FileManager.default.fileExists(atPath: target.path)
    }

    /// Every way the file can fail to decode: broken JSON, empty, and other JSON types.
    static let unreadable = [#"{"keepHistory":false,"#, "", "[]", #""text""#]

    @Test func noFileGivesTheDefaultsAndWritesNothing() {
        let (file, problems) = loadReporting()
        #expect(file.settings == Settings())
        #expect(file.problem == nil)
        #expect(problems.isEmpty)
        #expect(!exists(url))
    }

    @Test func aReadableFileIsLoadedAndLeftAsItIs() throws {
        let text = #"{"keepHistory":false,"trigger":"rightOption"}"#
        try write(text)
        let (file, problems) = loadReporting()
        #expect(file.settings == Settings(trigger: .rightOption, keepHistory: false))
        #expect(file.problem == nil)
        #expect(problems.isEmpty)
        #expect(try contents(url) == text)
        #expect(!exists(bad))
    }

    /// Files written while Sauti had an AI clean-up switch still carry its key.
    @Test(arguments: [true, false])
    func aFileWithTheRetiredSmartCleanupKeyLoadsAndTheNextSaveDropsIt(on: Bool) throws {
        try write(#"{"smartCleanup":\#(on),"sounds":false,"keepHistory":false}"#)
        let (file, problems) = loadReporting()
        #expect(file.settings == Settings(sounds: false, keepHistory: false))
        #expect(file.problem == nil)
        #expect(problems.isEmpty)
        #expect(!exists(bad))
        try file.update { $0.trigger = .rightOption }
        let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(saved["smartCleanup"] == nil)
        #expect(saved["trigger"] as? String == "rightOption")
        #expect(saved["sounds"] as? Bool == false)
    }

    @Test func aMenuChangeKeepsTipIdsThisBuildDoesNotKnow() throws {
        try write(#"{"tipsShown":["ready","from-a-later-build"]}"#)
        let file = SettingsFile(url: url)
        try file.update { $0.sounds = false }
        let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(saved["tipsShown"] as? [String] == ["ready", "from-a-later-build"])
        #expect(saved["sounds"] as? Bool == false)
    }

    /// The per-key decoder already turns a value it cannot read off; the rest of the file applies.
    @Test func anUnreadableKeepHistoryValueIsNotAFileProblem() throws {
        try write(#"{"keepHistory":"yes","sounds":false}"#)
        let (file, problems) = loadReporting()
        #expect(file.settings == Settings(sounds: false, keepHistory: false))
        #expect(file.problem == nil)
        #expect(problems.isEmpty)
    }

    @Test(arguments: unreadable)
    func anUnreadableFileGivesTheDefaultsWithHistoryOffAndKeepsACopy(text: String) throws {
        try write(text)
        let (file, problems) = loadReporting()
        #expect(file.settings == Settings(keepHistory: false))
        #expect(file.problem?.step == .decode)
        #expect(problems.map(\.step) == [.decode])
        #expect(problems.map(\.file) == ["settings.json"])
        #expect(try contents(url) == text)
        #expect(try contents(bad) == text)
    }

    /// A file that cannot be opened cannot be copied either.
    @Test func aFileThatCannotBeOpenedGivesTheDefaultsWithHistoryOff() throws {
        try write(#"{"keepHistory":true}"#)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        let (file, problems) = loadReporting()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(!file.settings.keepHistory)
        #expect(problems.map(\.step) == [.read])
        #expect(try contents(url) == #"{"keepHistory":true}"#)
    }

    @Test func aDanglingLinkGivesTheDefaultsWithHistoryOff() throws {
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: folder.appending(path: "gone.json"))
        let file = SettingsFile(url: url)
        #expect(!file.settings.keepHistory)
        #expect(file.problem?.step == .read)
    }

    @Test func aNewerUnreadableFileReplacesAnOlderCopy() throws {
        try write("old", to: bad)
        try write("{broken")
        _ = SettingsFile(url: url)
        #expect(try contents(bad) == "{broken")
    }

    @Test func anyMenuChangeSavesOverAnUnreadableFileAndClearsTheProblem() throws {
        try write("{broken")
        let file = SettingsFile(url: url)
        try file.update { $0.trigger = .rightCommand }
        #expect(file.problem == nil)
        let next = SettingsFile(url: url)
        #expect(next.settings == Settings(trigger: .rightCommand, keepHistory: false))
        #expect(next.problem == nil)
        #expect(try contents(bad) == "{broken")
    }

    @Test func savedSettingsLoadBack() throws {
        let file = SettingsFile(url: url)
        try file.update { $0 = Settings(trigger: .rightCommand, sounds: false, keepHistory: false) }
        #expect(SettingsFile(url: url).settings == Settings(trigger: .rightCommand, sounds: false, keepHistory: false))
    }

    /// The problem stays until a write succeeds.
    @Test func aSaveThatCannotBeWrittenIsThrownAndTheChangeLastsUntilQuit() throws {
        try write("{broken")
        let file = SettingsFile(url: url)
        try lockFolder()
        let problem = #expect(throws: FileProblem.self) { try file.update { $0.trigger = .rightCommand } }
        #expect(problem?.step == .write)
        #expect(problem?.file == "settings.json")
        #expect(file.settings.trigger == .rightCommand)
        #expect(file.problem?.step == .decode)
        #expect(try contents(url) == "{broken")
    }

    @Test func anUpdateThatChangesNothingWritesNothing() throws {
        let file = SettingsFile(url: url)
        try lockFolder()
        try file.update { $0.sounds = true }
        #expect(!exists(url))
    }

    @Test func aCopyOfAnUnreadableFileIsReported() throws {
        try write("{broken")
        #expect(SettingsFile(url: url).keptCopy)
        #expect(!SettingsFile(url: folder.appending(path: "none.json")).keptCopy)
    }

    @Test func aCopyThatCannotBeMadeIsNotClaimed() throws {
        try write("{broken")
        try lockFolder()
        let file = SettingsFile(url: url)
        #expect(file.problem?.step == .decode)
        #expect(!file.keptCopy)
        #expect(!exists(bad))
    }
}
