import Testing
@testable import SautiCore

@Suite struct EngineStateTests {
    private static let offline = "The Internet connection appears to be offline."
    private static let fn = "Fn (🌐)"

    // MARK: menu line

    @Test(arguments: [
        (EngineState.loading(.starting), "Loading speech model…"),
        (.loading(.downloading(percent: 42)), "Downloading speech model: 42%"),
        (.loading(.preparing), "Preparing speech model…"),
        (.failed(reason: offline), "⚠ Speech model failed to load (click to retry): \(offline)"),
    ])
    func theMenuLineFollowsTheEngineState(engine: EngineState, line: String) {
        #expect(EngineStatus.menuLine(engine: engine, wordList: .active, trigger: Self.fn) == line)
    }

    @Test(arguments: [
        (WordListState.active, "Ready: hold Fn (🌐) and speak"),
        (.empty, "Ready (no word list): hold Fn (🌐) and speak"),
        (.loading, "Ready (word list loading): hold Fn (🌐) and speak"),
        (.failed(reason: offline), "Ready (word list failed to load: click to retry): hold Fn (🌐) and speak"),
    ])
    func aReadyLineNamesTheWordListState(wordList: WordListState, line: String) {
        #expect(EngineStatus.menuLine(engine: .ready, wordList: wordList, trigger: Self.fn) == line)
    }

    /// The trigger is read each time the menu opens, so a changed key shows at once.
    @Test(arguments: ["Fn (🌐)", "Right Option", "Right Command"])
    func aReadyLineNamesTheCurrentTrigger(trigger: String) {
        #expect(EngineStatus.menuLine(engine: .ready, wordList: .active, trigger: trigger)
            == "Ready: hold \(trigger) and speak")
    }

    /// The first menu line is clickable whenever a model failed, so either model can be retried
    /// after the automatic retries stop.
    @Test(arguments: [
        (EngineState.failed(reason: offline), WordListState.loading, true),
        (.ready, .failed(reason: offline), true),
        (.ready, .active, false),
        (.ready, .empty, false),
        (.ready, .loading, false),
        (.loading(.preparing), .loading, false),
    ])
    func theMenuLineOffersARetryWhenAModelFailed(engine: EngineState, wordList: WordListState, retry: Bool) {
        #expect(EngineStatus.offersRetry(engine: engine, wordList: wordList) == retry)
    }

    // MARK: progress

    @Test(arguments: [(0.0, 0), (0.423, 42), (0.999, 99), (1.0, 100), (-0.2, 0), (1.7, 100), (Double.nan, 0)])
    func downloadProgressIsAWholePercentInRange(fraction: Double, percent: Int) {
        #expect(LoadProgress.downloading(fraction: fraction) == .downloading(percent: percent))
    }

    @Test func progressMovesALoadingState() {
        #expect(EngineState.loading(.starting).applying(.downloading(percent: 5)) == .loading(.downloading(percent: 5)))
        #expect(EngineState.loading(.downloading(percent: 99)).applying(.preparing) == .loading(.preparing))
    }

    /// FluidAudio gives a repo's download 0...0.5 of the operation; the menu shows the download alone.
    @Test(arguments: [(0.0, 0), (0.1, 20), (0.25, 50), (0.4995, 99), (0.5, 100)])
    func aDownloadReportIsScaledToTheDownloadAlone(fraction: Double, percent: Int) {
        #expect(LoadProgress.fromDownload(fraction: fraction, totalFiles: 4) == .downloading(percent: percent))
    }

    /// A cached repo reports a finished download of 0 files: nothing is downloaded.
    @Test(arguments: [0.0, 0.5])
    func aCachedModelReportIsPreparingNotDownloading(fraction: Double) {
        #expect(LoadProgress.fromDownload(fraction: fraction, totalFiles: 0) == .preparing)
    }

    /// One callback is one `Task`, so reports can arrive out of order within an attempt.
    @Test func theDownloadPercentNeverFallsWithinAnAttempt() {
        let state = EngineState.loading(.downloading(percent: 60))
        #expect(state.applying(.downloading(percent: 55)) == state)
        #expect(state.applying(.downloading(percent: 61)) == .loading(.downloading(percent: 61)))
    }

    @Test func aLateReportDoesNotTakeALoadBackAStep() {
        #expect(EngineState.loading(.preparing).applying(.downloading(percent: 90)) == .loading(.preparing))
        #expect(EngineState.loading(.preparing).applying(.starting) == .loading(.preparing))
        #expect(EngineState.loading(.downloading(percent: 10)).applying(.starting)
            == .loading(.downloading(percent: 10)))
    }

    @Test func onlyTheNewestAttemptsReportsAreTaken() {
        var attempts = LoadAttempts()
        let first = attempts.begin()
        #expect(attempts.accepts(first))
        let second = attempts.begin()
        #expect(!attempts.accepts(first))
        #expect(attempts.accepts(second))
    }

    /// Progress reports hop over from another queue and can arrive after the load ended.
    @Test(arguments: [EngineState.ready, .failed(reason: offline)])
    func lateProgressDoesNotReopenAFinishedLoad(state: EngineState) {
        #expect(state.applying(.downloading(percent: 80)) == state)
    }

    // MARK: retry

    /// A failed load must not leave the engine unusable: the next caller starts a new attempt.
    @Test func aCallerAfterAFailedLoadStartsANewAttempt() {
        #expect(EngineState.failed(reason: Self.offline).loadStep(attemptRunning: false) == .start)
    }

    @Test(arguments: [
        (EngineState.ready, false, EngineState.LoadStep.none),
        (.ready, true, .none),
        (.loading(.starting), false, .start),
        (.loading(.downloading(percent: 10)), true, .wait),
        (.failed(reason: offline), true, .wait),
        (.failed(reason: offline), false, .start),
    ])
    func eachStateHasOneLoadStep(state: EngineState, attemptRunning: Bool, step: EngineState.LoadStep) {
        #expect(state.loadStep(attemptRunning: attemptRunning) == step)
    }

    @Test func automaticRetriesBackOffAndThenStop() {
        var retry = LoadRetry()
        #expect(retry.delayAfterFailure() == .seconds(30))
        #expect(retry.delayAfterFailure() == .seconds(120))
        #expect(retry.delayAfterFailure() == .seconds(600))
        #expect(retry.delayAfterFailure() == nil)
        #expect(retry.delayAfterFailure() == nil)
    }

    @Test func aSuccessfulLoadStartsTheBackOffAgain() {
        var retry = LoadRetry()
        _ = retry.delayAfterFailure()
        _ = retry.delayAfterFailure()
        retry.reset()
        #expect(retry.delayAfterFailure() == .seconds(30))
    }

    // MARK: dictation while not ready

    @Test(arguments: [
        EngineState.loading(.starting), .loading(.downloading(percent: 42)), .loading(.preparing),
        .failed(reason: offline),
    ])
    func aDictationMadeBeforeTheModelIsReadyWaitsWithANotice(state: EngineState) {
        #expect(!state.isReady)
        #expect(state.waitingNotice == "Waiting for the speech model…")
    }

    @Test func aDictationMadeWhenReadyShowsNoNotice() {
        #expect(EngineState.ready.isReady)
        #expect(EngineState.ready.waitingNotice == nil)
    }

    @Test(arguments: [
        (EngineState.failed(reason: offline), true), (.ready, false), (.loading(.starting), false),
    ])
    func onlyAFailedLoadIsAFailure(state: EngineState, failed: Bool) {
        #expect(state.hasFailed == failed)
    }

    /// The recording is not kept, so the pill must not suggest the text will still come. The
    /// reason is left to the menu line: the pill shows about 66 characters at most.
    @Test func aFailedDictationSaysItWasLostAndHowToRetry() {
        #expect(EngineStatus.dictationLost == "Dictation lost: the speech model did not load. Retry from the menu")
        #expect(EngineStatus.dictationLost.count <= 66)
    }
}
