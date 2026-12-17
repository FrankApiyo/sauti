/// The newest word list asked for. Building a boosting session takes time, so two
/// requests can finish out of order; only the newest may become active.
public struct LatestVocabulary: Sendable {
    public private(set) var words: [String] = []
    private var generation = 0

    public init() {}

    /// Records `words` as the newest list and returns its ticket.
    public mutating func request(_ words: [String]) -> Int {
        generation += 1
        self.words = words
        return generation
    }

    /// The newest list with its ticket, for a build that starts later (after a model load).
    public var latest: (words: [String], ticket: Int) { (words, generation) }

    public func isNewest(_ ticket: Int) -> Bool {
        ticket == generation
    }
}

/// The word-list (CTC) model and the user's list, as shown in the menu.
public enum WordListState: Equatable, Sendable {
    case loading
    case active
    case empty
    case failed(reason: String)

    /// The state after a boosting-session build threw. An older session that is still in use
    /// keeps its state; with no session left, the newest request's failure is shown.
    public func afterFailedBuild(reason: String, isNewest: Bool, sessionActive: Bool) -> WordListState {
        isNewest && !sessionActive ? .failed(reason: reason) : self
    }
}

/// What "Reload word list and corrections" did with the word list.
public enum WordListReload: Equatable, Sendable {
    case applied
    case empty
    /// The models are not loaded yet; the list applies once they are.
    case pending
    case unavailable(reason: String)
    /// A newer reload replaced this one and reports instead.
    case superseded
    /// The named lists could not be read, so they were taken as empty.
    case unreadable(files: [String])

    public var message: String? {
        switch self {
        case .applied: "Word list reloaded"
        case .empty: "Word list reloaded: it has no words"
        case .pending: "Word list saved: it applies once the speech model has loaded"
        case .unavailable(let reason): "Word list model not available: \(reason)"
        case .superseded: nil
        case .unreadable(let files): Self.unreadableMessage(files)
        }
    }

    private static func unreadableMessage(_ files: [String]) -> String? {
        guard let last = files.last else { return nil }
        let named = files.count == 1 ? last : files.dropLast().joined(separator: ", ") + " and " + last
        return "Could not read \(named): save \(files.count == 1 ? "it" : "them") as plain text (UTF-8)"
    }
}
