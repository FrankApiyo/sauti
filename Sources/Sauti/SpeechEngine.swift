import FluidAudio
import Foundation
import SautiCore

/// Parakeet TDT 0.6B v2 on the Neural Engine, with the user's word list boosted by a
/// small CTC model. Kept resident once loaded so every dictation is instant. LoadRetry says
/// when a failed load is tried again.
actor SpeechEngine {
    typealias Snapshot = (engine: EngineState, wordList: WordListState)

    private var manager: AsrManager?
    private var ctcModels: CtcModels?
    private var boosting: VocabularyBoostingSession?
    private var loading: Task<Void, Error>?
    private var wordListLoading: Task<Void, Never>?
    private var vocabulary = LatestVocabulary()
    private var retry = LoadRetry()
    private var attempts = LoadAttempts()
    private var retryTimer: Task<Void, Never>?
    private var state = EngineState.loading(.starting)
    private var wordList = WordListState.loading
    private let continuation: AsyncStream<Snapshot>.Continuation

    /// The newest engine and word-list state; a consumer that falls behind sees only the latest.
    nonisolated let updates: AsyncStream<Snapshot>

    /// Hugging Face commits the models are loaded from, so a change on a repo's `main` cannot
    /// change the files Sauti runs. Change them only together with a FluidAudio version bump, to
    /// the SHAs from `git ls-remote https://huggingface.co/<repo> refs/heads/main`.
    static let modelRevisions = [
        "FluidInference/parakeet-tdt-0.6b-v2-coreml": "ee09c569f73759e6d44c9bd16766f477b2b36d39",
        "FluidInference/parakeet-ctc-110m-coreml": "accdafd8cf8a2ff1cabe3c11e54416b405d409aa",
    ]

    init() {
        (updates, continuation) = AsyncStream.makeStream(of: Snapshot.self, bufferingPolicy: .bufferingNewest(1))
        ModelRegistry.revisionOverrides = Self.modelRevisions
    }

    func load(vocabulary words: [String]) async throws {
        _ = vocabulary.request(words)
        try await prepare()
    }

    /// Loads whatever is missing: the speech model, then the word-list model in the background.
    /// When only the word list failed, this loads its model again or, if the model is loaded
    /// and the session build failed, builds the newest list again.
    func prepare() async throws {
        try await loadSpeechModel()
        guard ctcModels != nil, case .failed = wordList else { return loadWordListModel() }
        let latest = vocabulary.latest
        _ = try? await apply(latest.words, ticket: latest.ticket)
    }

    private func loadSpeechModel() async throws {
        switch state.loadStep(attemptRunning: loading != nil) {
        case .none: return
        case .wait: try await loading?.value
        case .start:
            publish(engine: .loading(.starting))
            let attempt = attempts.begin()
            let task = Task { try await self.runSpeechModelLoad(attempt: attempt) }
            loading = task
            try await task.value
        }
    }

    private func runSpeechModelLoad(attempt: Int) async throws {
        defer { loading = nil }
        do {
            let models = try await AsrModels.downloadAndLoad(version: .v2, progressHandler: progressHandler(attempt: attempt))
            let manager = AsrManager(config: .default)
            try await manager.loadModels(models)
            self.manager = manager
        } catch {
            Log.engine.failure("Speech model load", error)
            publish(engine: .failed(reason: error.localizedDescription))
            scheduleRetry()
            throw error
        }
        retry.reset()
        publish(engine: .ready)
        loadWordListModel()
    }

    private nonisolated func progressHandler(attempt: Int) -> ProgressHandler {
        { [weak self] progress in
            Task { await self?.loadDidProgress(LoadProgress(progress), attempt: attempt) }
        }
    }

    private func loadDidProgress(_ progress: LoadProgress, attempt: Int) {
        guard attempts.accepts(attempt) else { return }
        publish(engine: state.applying(progress))
    }

    private func scheduleRetry() {
        guard let delay = retry.delayAfterFailure() else { return }
        retryTimer?.cancel()
        retryTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            try? await self?.prepare()
        }
    }

    /// Asks for `words`. Before the models are loaded the list is kept and applied after
    /// them; a word-list model that failed to load is tried again first.
    func setVocabulary(_ words: [String]) async throws -> WordListReload {
        let ticket = vocabulary.request(words)
        guard manager != nil else { return .pending }
        loadWordListModel()
        await wordListLoading?.value
        guard ctcModels != nil else {
            if case .failed(let reason) = wordList { return .unavailable(reason: reason) }
            return .pending
        }
        return try await apply(words, ticket: ticket)
    }

    /// Loads the CTC model unless it is loaded or loading, then applies the newest list.
    private func loadWordListModel() {
        guard manager != nil, ctcModels == nil, wordListLoading == nil else { return }
        publish(wordList: .loading)
        wordListLoading = Task {
            defer { self.wordListLoading = nil }
            do {
                self.ctcModels = try await CtcModels.downloadAndLoad(variant: .ctc110m)
            } catch {
                Log.engine.failure("Word-list model load", error)
                self.publish(wordList: .failed(reason: error.localizedDescription))
                self.scheduleRetry()
                return
            }
            let latest = self.vocabulary.latest
            _ = try? await self.apply(latest.words, ticket: latest.ticket)
        }
    }

    /// Builds the boosting session; a build that a newer request overtook is dropped.
    private func apply(_ words: [String], ticket: Int) async throws -> WordListReload {
        guard let ctcModels else { return .pending }
        guard !words.isEmpty else {
            guard vocabulary.isNewest(ticket) else { return .superseded }
            boosting = nil
            publish(wordList: .empty)
            return .empty
        }
        let context = CustomVocabularyContext(
            terms: words.map { CustomVocabularyTerm(text: $0) }, minTermLength: WordListFile.minimumTermLength)
        let session: VocabularyBoostingSession
        do {
            session = try await VocabularyBoostingSession(vocabulary: context, ctcModels: ctcModels)
        } catch {
            Log.engine.failure("Word-list build", error, withDescription: false)
            publish(wordList: wordList.afterFailedBuild(reason: error.localizedDescription,
                                                        isNewest: vocabulary.isNewest(ticket),
                                                        sessionActive: boosting != nil))
            throw error
        }
        guard vocabulary.isNewest(ticket) else { return .superseded }
        boosting = session
        publish(wordList: .active)
        return .applied
    }

    private func publish(engine: EngineState? = nil, wordList: WordListState? = nil) {
        let next = (engine: engine ?? state, wordList: wordList ?? self.wordList)
        guard next.engine != state || next.wordList != self.wordList else { return }
        state = next.engine
        self.wordList = next.wordList
        continuation.yield(next)
    }

    /// Waits for a model that is still loading, and starts another attempt after a failed one.
    func transcribe(_ samples: [Float]) async throws -> String {
        do {
            try await loadSpeechModel()
        } catch {
            throw EngineError.modelNotLoaded
        }
        guard let manager else { throw EngineError.modelNotLoaded }
        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        let result = try await manager.transcribe(samples, decoderState: &state)
        guard let boosting else { return result.text }
        let rescored = await boosting.rescore(text: result.text, tokenTimings: result.tokenTimings ?? [], audioSamples: samples)
        return rescored?.text ?? result.text
    }

    enum EngineError: LocalizedError {
        case modelNotLoaded
        var errorDescription: String? {
            switch self {
            case .modelNotLoaded: EngineStatus.dictationLost
            }
        }
    }
}

private extension LoadProgress {
    init(_ progress: DownloadProgress) {
        switch progress.phase {
        case .listing: self = .starting
        case .downloading(_, let totalFiles):
            self = .fromDownload(fraction: progress.fractionCompleted, totalFiles: totalFiles)
        case .compiling: self = .preparing
        }
    }
}
