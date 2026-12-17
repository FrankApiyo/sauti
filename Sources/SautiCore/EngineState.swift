/// How far a speech-model load has come.
public enum LoadProgress: Equatable, Sendable {
    case starting
    case downloading(percent: Int)
    /// Compiling the downloaded or cached model for this Mac.
    case preparing

    public static func downloading(fraction: Double) -> LoadProgress {
        guard fraction.isFinite else { return .downloading(percent: 0) }
        return .downloading(percent: Int(min(max(fraction, 0), 1) * 100))
    }

    /// Maps a FluidAudio `.downloading` report. A repo load gives its download the range
    /// 0...0.5 (compiling takes the rest), and a repo already in the cache reports 0 files.
    public static func fromDownload(fraction: Double, totalFiles: Int) -> LoadProgress {
        totalFiles == 0 ? .preparing : .downloading(fraction: fraction / downloadShare)
    }

    private static let downloadShare = 0.5

    /// Within one attempt a load only moves forward: starting, then a rising download percent, then preparing.
    func isAhead(of other: LoadProgress) -> Bool {
        switch (self, other) {
        case (.downloading(let new), .downloading(let old)): new > old
        default: rank > other.rank
        }
    }

    private var rank: Int {
        switch self {
        case .starting: 0
        case .downloading: 1
        case .preparing: 2
        }
    }
}

/// Numbers the load attempts, so that a progress report from an earlier attempt,
/// which can arrive late, does not show during the next one.
public struct LoadAttempts: Sendable {
    public private(set) var current = 0

    public init() {}

    public mutating func begin() -> Int {
        current += 1
        return current
    }

    public func accepts(_ attempt: Int) -> Bool {
        attempt == current
    }
}

/// Where the speech model is. A dictation made while it loads waits for it; LoadRetry says
/// when a failed load is tried again.
public enum EngineState: Equatable, Sendable {
    case loading(LoadProgress)
    case ready
    case failed(reason: String)

    public enum LoadStep: Equatable, Sendable {
        case none
        case wait
        case start
    }

    /// What a caller that needs the model does: nothing, wait for the running attempt, or start one.
    public func loadStep(attemptRunning: Bool) -> LoadStep {
        if isReady { return .none }
        return attemptRunning ? .wait : .start
    }

    /// Progress moves only a loading state, and only forward; a report that arrives late
    /// (after the load ended, or behind a newer report) is dropped.
    public func applying(_ progress: LoadProgress) -> EngineState {
        guard case .loading(let current) = self, progress.isAhead(of: current) else { return self }
        return .loading(progress)
    }

    public var isReady: Bool { self == .ready }

    public var hasFailed: Bool {
        if case .failed = self { return true }
        return false
    }

    /// The pill shown while a finished dictation waits for the model; nil when no wait is needed.
    public var waitingNotice: String? { isReady ? nil : EngineStatus.waiting }
}

/// After a failed load of either model, tries again on its own after 30 s, 2 min and 10 min.
/// The speech model and the word-list model share these retries. After that, the speech model
/// is tried again by a dictation or a click on the first menu line; the word-list model by that
/// click or by "Reload word list and corrections".
public struct LoadRetry: Sendable {
    public static let delays: [Duration] = [.seconds(30), .seconds(120), .seconds(600)]
    private var failures = 0

    public init() {}

    /// Counts a failure and returns how long to wait before the automatic retry, if any is left.
    public mutating func delayAfterFailure() -> Duration? {
        defer { failures += 1 }
        return failures < Self.delays.count ? Self.delays[failures] : nil
    }

    public mutating func reset() {
        failures = 0
    }
}

/// Text built from the live state each time it is shown.
public enum EngineStatus {
    public static let waiting = "Waiting for the speech model…"

    /// The first line of the menu; `trigger` is the hold-to-talk key's label.
    public static func menuLine(engine: EngineState, wordList: WordListState, trigger: String) -> String {
        switch engine {
        case .loading(.starting): "Loading speech model…"
        case .loading(.downloading(let percent)): "Downloading speech model: \(percent)%"
        case .loading(.preparing): "Preparing speech model…"
        case .failed(let reason): "⚠ Speech model failed to load (click to retry): \(reason)"
        case .ready: "Ready\(note(wordList)): hold \(trigger) and speak"
        }
    }

    /// Whether clicking the first menu line retries a failed load.
    public static func offersRetry(engine: EngineState, wordList: WordListState) -> Bool {
        if engine.hasFailed { return true }
        if case .failed = wordList { return true }
        return false
    }

    private static func note(_ wordList: WordListState) -> String {
        switch wordList {
        case .active: ""
        case .empty: " (no word list)"
        case .loading: " (word list loading)"
        case .failed: " (word list failed to load: click to retry)"
        }
    }

    /// The pill shown when a dictation could not be transcribed because the load failed again.
    public static let dictationLost = "Dictation lost: the speech model did not load. Retry from the menu"

}
