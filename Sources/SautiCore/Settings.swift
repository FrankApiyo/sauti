import Foundation

public enum TriggerKey: String, Codable, CaseIterable, Sendable {
    case fn, rightOption, rightCommand

    public var label: String {
        switch self {
        case .fn: "Fn (🌐)"
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        }
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey
    public var sounds: Bool
    public var preferBuiltInMic: Bool
    public var keepHistory: Bool
    /// Ids of the one-time pill messages already shown, kept as written so that ids from other
    /// builds survive a save.
    public var tipsShown: [String]

    public init(
        trigger: TriggerKey = .fn, sounds: Bool = true,
        preferBuiltInMic: Bool = true, keepHistory: Bool = true, tipsShown: [String] = []
    ) {
        self.trigger = trigger
        self.sounds = sounds
        self.preferBuiltInMic = preferBuiltInMic
        self.keepHistory = keepHistory
        self.tipsShown = tipsShown
    }

    /// Each key is read on its own, so a missing or mistyped key keeps its default and
    /// the rest of a hand-edited file still applies. keepHistory is a privacy opt-out:
    /// a value that is there but cannot be read turns history off.
    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Settings()
        trigger = (try? keys.decode(TriggerKey.self, forKey: .trigger)) ?? defaults.trigger
        sounds = (try? keys.decode(Bool.self, forKey: .sounds)) ?? defaults.sounds
        preferBuiltInMic = (try? keys.decode(Bool.self, forKey: .preferBuiltInMic)) ?? defaults.preferBuiltInMic
        keepHistory =
            keys.contains(.keepHistory)
            ? (try? keys.decode(Bool.self, forKey: .keepHistory)) ?? false
            : defaults.keepHistory
        tipsShown = (try? keys.decode([String].self, forKey: .tipsShown)) ?? defaults.tipsShown
    }
}

/// settings.json, read once at launch and written on each change.
public final class SettingsFile {
    private let url: URL
    public private(set) var settings: Settings
    /// Why the file could not be read at launch. Settings are then at their defaults with history
    /// off, and a copy of the file is kept as `<name>.bad` when it can be. The next write clears it.
    public private(set) var problem: FileProblem?
    /// The unreadable file was copied to `<name>.bad`.
    public private(set) var keptCopy = false

    /// A file (or a link, even a dangling one) that is there but cannot be read is passed to `report`.
    public init(url: URL, report: (FileProblem) -> Void = { _ in }) {
        self.url = url
        settings = Settings()
        guard (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil else { return }
        do {
            settings = try Self.load(url)
        } catch {
            settings = Settings(keepHistory: false)
            problem = error
            report(error)
            let copy = url.appendingPathExtension("bad")
            try? FileManager.default.removeItem(at: copy)
            keptCopy = (try? FileManager.default.copyItem(at: url, to: copy)) != nil
        }
    }

    private static func load(_ url: URL) throws(FileProblem) -> Settings {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw FileProblem(.read, url, error)
        }
        do {
            return try JSONDecoder().decode(Settings.self, from: data)
        } catch {
            throw FileProblem(.decode, url, error)
        }
    }

    /// The change applies until quit even when the file cannot be written; the failed write is thrown.
    public func update(_ change: (inout Settings) -> Void) throws(FileProblem) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        settings = next
        do {
            try JSONEncoder().encode(next).write(to: url, options: .atomic)
            problem = nil
        } catch {
            throw FileProblem(.write, url, error)
        }
    }
}
