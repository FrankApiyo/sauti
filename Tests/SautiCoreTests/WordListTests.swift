import Testing
@testable import SautiCore

@Suite struct WordListTests {
    @Test func startsWithNoWords() {
        let vocabulary = LatestVocabulary()
        #expect(vocabulary.latest.words.isEmpty)
    }

    /// A reload while the models load: the load applies `latest` when it finishes.
    @Test func aListAskedForDuringTheLoadIsTheOneAppliedAfterIt() {
        var vocabulary = LatestVocabulary()
        _ = vocabulary.request(["ripgrep"])
        let reload = vocabulary.request(["ripgrep", "Kubernetes"])
        #expect(vocabulary.latest.words == ["ripgrep", "Kubernetes"])
        #expect(vocabulary.latest.ticket == reload)
        #expect(vocabulary.isNewest(vocabulary.latest.ticket))
    }

    /// Two reloads whose builds finish out of order: the older one must not replace the newer.
    @Test func onlyTheNewestRequestMayBecomeActive() {
        var vocabulary = LatestVocabulary()
        let first = vocabulary.request(["A"])
        #expect(vocabulary.isNewest(first))
        let second = vocabulary.request(["B"])
        #expect(first != second)
        #expect(!vocabulary.isNewest(first))
        #expect(vocabulary.isNewest(second))
    }

    @Test func aRepeatedListStillGetsANewTicket() {
        var vocabulary = LatestVocabulary()
        let first = vocabulary.request(["A"])
        let second = vocabulary.request(["A"])
        #expect(!vocabulary.isNewest(first))
        #expect(vocabulary.isNewest(second))
    }

    @Test(arguments: [
        (WordListReload.applied, "Word list reloaded"),
        (.empty, "Word list reloaded: it has no words"),
        (.pending, "Word list saved: it applies once the speech model has loaded"),
        (.unavailable(reason: "The Internet connection appears to be offline."),
         "Word list model not available: The Internet connection appears to be offline."),
        (.unreadable(files: ["vocabulary.txt"]), "Could not read vocabulary.txt: save it as plain text (UTF-8)"),
        (.unreadable(files: ["corrections.txt"]), "Could not read corrections.txt: save it as plain text (UTF-8)"),
    ])
    func eachReloadOutcomeSaysWhatHappened(outcome: WordListReload, message: String) {
        #expect(outcome.message == message)
    }

    /// A second message in a row would replace the first before it can be read.
    @Test func oneMessageNamesEveryUnreadableList() {
        #expect(WordListReload.unreadable(files: ["vocabulary.txt", "corrections.txt"]).message
            == "Could not read vocabulary.txt and corrections.txt: save them as plain text (UTF-8)")
        #expect(WordListReload.unreadable(files: []).message == nil)
    }

    /// The newer reload shows its own message, so the replaced one stays silent.
    @Test func aReplacedReloadShowsNothing() {
        #expect(WordListReload.superseded.message == nil)
    }

    @Test(arguments: [
        WordListReload.pending, .unavailable(reason: "x"), .empty, .superseded, .unreadable(files: ["vocabulary.txt"]),
    ])
    func onlyAnAppliedListIsCalledReloadedWithoutQualification(outcome: WordListReload) {
        #expect(outcome.message != "Word list reloaded")
    }

    /// A reload that overtook the launch build fails: no session is active and nothing loads.
    @Test func aFailedNewestBuildWithNoSessionShowsTheFailure() {
        #expect(WordListState.loading.afterFailedBuild(reason: "build failed", isNewest: true, sessionActive: false)
            == .failed(reason: "build failed"))
    }

    /// After a failed rebuild the old list is still active.
    @Test func aFailedBuildKeepsAnOlderSessionThatIsStillInUse() {
        #expect(WordListState.active.afterFailedBuild(reason: "x", isNewest: true, sessionActive: true) == .active)
    }

    /// A newer request is still building and will report its own state.
    @Test func aFailedOlderBuildChangesNothing() {
        #expect(WordListState.loading.afterFailedBuild(reason: "x", isNewest: false, sessionActive: false) == .loading)
    }
}
