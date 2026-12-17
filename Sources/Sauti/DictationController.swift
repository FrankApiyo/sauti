import AppKit
import SautiCore

/// Joins the pieces: keyboard gestures start and stop the mic, audio goes to the
/// engine, text goes through the text rules and lands at the cursor. Transcripts are
/// inserted in the order they were spoken.
@MainActor
final class DictationController {
    let store: SettingsStore
    private let hotkeys: HotkeyMonitor
    let engine = SpeechEngine()
    let history: History
    private let capture = AudioCapture()
    private let overlay = Overlay()
    /// Whether secure input was on when the recording started.
    private var secureAtStart = false
    /// Why the last press did not record; a double tap may lock hands-free after its notice was decided.
    private var lastRefusal: PressRefusal?
    private var held = HeldDictation()
    private var pendingDictations = 0
    private var correctionsProblemShown = false
    private var quitting = false
    private var queue: Task<Void, Never>?
    private var confirmWork: DispatchWorkItem?
    private var tips: TipPlan
    /// Counts pill messages, so a tip can tell whether its dictation raised one.
    private var messagesRaised = 0
    var onStateChange: (() -> Void)?
    /// Whether the menu shows a warning.
    var warningsShown: () -> Bool = { true }
    /// Called after a dictation is pasted or held whose text has "scratch that" after a comma before a
    /// stop, a comma or the end (", scratch that,"), or ", no wait,", and in which "scratch that"
    /// removed nothing. It carries no text, only whether the dictation raised another pill message.
    var onScratchNearMiss: ((_ raisedMessage: Bool) -> Void)?

    private(set) var isRecording = false
    var hasPendingDictations: Bool { pendingDictations > 0 }
    var hasHeldDictation: Bool { !held.isEmpty }
    /// For when no unlock notification arrives.
    var hasUnlockNotice: Bool { held.hasNoticeAtUnlock }
    private(set) var engineState = EngineState.loading(.starting)
    private(set) var wordListState = WordListState.loading

    init(store: SettingsStore, hotkeys: HotkeyMonitor) {
        self.store = store
        self.hotkeys = hotkeys
        tips = TipPlan(shown: store.settings.tipsShown, canSave: store.readProblemNotice == nil)
        history = History(url: store.historyURL, persist: store.settings.keepHistory, report: Log.files.problem)
        capture.onLevel = { [weak self] level in self?.overlay.level(level) }
        onScratchNearMiss = { [weak self] raised in self?.showCommandHint(raisedMessage: raised) }
        TextInserter.onClipboardRestored = { [weak self] in self?.overlay.withdraw(.copied) }
        TextInserter.onRestoreNotice = { [weak self] in self?.show(.message($0), important: true) }
        capture.onDeviceLost = { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isRecording else { return }
                self.hotkeys.resetGesture()
                self.finish()
            }
        }
        if let notice = store.readProblemNotice { show(.message(notice), important: true) }
        if history.problem != nil { showHistoryProblem() }
        Task { [weak self, updates = engine.updates] in
            for await snapshot in updates {
                let becameReady = self?.engineState.isReady == false && snapshot.engine.isReady
                self?.engineState = snapshot.engine
                self?.wordListState = snapshot.wordList
                self?.onStateChange?()
                if becameReady { self?.offerReadyHint() }
            }
        }
    }

    /// For sleep, the lock screen and a switch to another user's session.
    func userStepsAway() {
        let steps = AwayPlan.steps(gestureIdle: hotkeys.gestureIsIdle,
                                   concealedCopyPending: TextInserter.concealedCopyPending)
        for step in steps {
            switch step {
            case .cancelRecording:
                hotkeys.resetGesture()
                cancel()
            case .forgetSecureHeld:
                forgetSecureHeld()
            case .restoreConcealedCopy:
                TextInserter.restorePendingNow()
            }
        }
    }

    func showNotice(_ text: String) {
        show(.message(text))
    }

    func setKeepHistory(_ keep: Bool) {
        changingHistory { history.persist = keep }
    }

    func clearHistory() {
        changingHistory { history.clear() }
        withdrawHeldNotice(if: held.forget())
        onStateChange?()
    }

    private func forgetSecureHeld() {
        withdrawHeldNotice(if: held.forgetSecure())
    }

    private func withdrawHeldNotice(if dropped: Bool) {
        if dropped { overlay.withdraw(.held) }
    }

    /// Says so once when the history files go from fine to failing.
    private func changingHistory(_ change: () -> Void) {
        let hadProblem = history.problem != nil
        change()
        if !hadProblem, history.problem != nil { showHistoryProblem() }
    }

    private func showHistoryProblem() {
        show(.message("History file problem: see the log"), important: true)
    }

    /// corrections.txt that cannot be read says so once, at the first dictation that finds it so.
    private func correctionsNoticingReadProblem() -> Replacements {
        let corrections = store.corrections()
        let unreadable = store.correctionsReadProblem != nil
        let message = WordListReload.unreadable(files: ["corrections.txt"]).message
        if unreadable, !correctionsProblemShown, let message { show(.message(message), important: true) }
        correctionsProblemShown = unreadable
        return corrections
    }

    private func addToHistory(_ text: String) {
        changingHistory { history.add(text) }
    }

    /// A new key ends the old key's gesture, so a recording open at the change is cancelled.
    func changeTrigger(to key: TriggerKey) {
        updateSettings { $0.trigger = key }
        guard key != hotkeys.trigger else { return }
        hotkeys.trigger = key
        cancel()
    }

    func updateSettings(_ change: (inout Settings) -> Void) {
        if !store.update(change) { show(.message("Could not save settings: changes last until you quit")) }
    }

    func prepareMicrophone() {
        capture.preferBuiltInMic = store.settings.preferBuiltInMic
        capture.prepare()
    }

    /// The outcome shows in `engineState`; a failure is retried by the engine. A vocabulary.txt that
    /// cannot be read says so once here; Reload says it again.
    func loadEngine() async {
        let vocabulary = store.vocabulary()
        if store.vocabularyReadProblem != nil, let message = WordListReload.unreadable(files: ["vocabulary.txt"]).message {
            show(.message(message), important: true)
        }
        try? await engine.load(vocabulary: vocabulary)
    }

    func retryEngine() {
        Task { [engine] in try? await engine.prepare() }
    }

    func reloadWords() async {
        store.reloadCorrections()
        do {
            let outcome = try await engine.setVocabulary(store.vocabulary())
            let unreadable = [
                store.vocabularyReadProblem.map { _ in "vocabulary.txt" },
                store.correctionsReadProblem.map { _ in "corrections.txt" },
            ].compactMap { $0 }
            correctionsProblemShown = store.correctionsReadProblem != nil
            let reload = unreadable.isEmpty ? outcome : WordListReload.unreadable(files: unreadable)
            if let message = reload.message { show(.message(message)) }
        } catch {
            show(.message("Word list not loaded: \(error.localizedDescription)"))
        }
    }

    /// The text was finished for the app it was dictated into; it is finished again for the app
    /// it goes to, read after the waits, so a line break never reaches a terminal.
    func pasteLast() {
        guard !quitting else { return }
        let taken = held.take(orLast: history.last?.text)
        guard let paste = taken.paste else { return show(.message("Nothing dictated yet")) }
        noteUsed(.pasteLast)
        withdrawHeldNotice(if: taken.withdrawNotice)
        Task {
            await TextInserter.serially {
                let prepared = await TextInserter.prepare()
                let style = AppStyle.forBundle(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
                let finished = style.finish(paste.text)
                guard !finished.isEmpty else { return self.show(.message(DictationText.terminalLineBreakNotice)) }
                let secureNow = Session.secureInput
                self.report(TextInserter.commit(finished, prepared, secureInput: secureNow,
                                                heldSecret: paste.secure && !secureNow,
                                                keyPresses: self.hotkeys.keyPresses))
            }
        }
    }

    /// A secret dropped, or a dictation held, while the user was away says so once they are back.
    func screenUnlocked() {
        let notices = held.takeNoticesAtUnlock()
        if let dropped = notices.dropped { show(.message(dropped), important: true) }
        if let notice = notices.held { show(.message(notice), important: true, tag: .held) }
    }

    func perform(_ actions: [GestureAction]) {
        actions.forEach(perform)
    }

    private func perform(_ action: GestureAction) {
        switch action {
        case .startRecording: start()
        case .enterHandsFree:
            guard isRecording else { return refuseHandsFree() }
            noteUsed(.handsFree)
            confirmWork?.cancel()
            if store.settings.sounds { Sounds.start() }
            overlay.show(.listening(handsFree: true))
        case .stopAndTranscribe: finish()
        case .stopAtTimeLimit: finish(atTimeLimit: true)
        case .cancel: cancel()
        }
    }

    /// A reset gesture (failed start, sleep, lost device) leaves earlier actions queued; a stale start is skipped.
    private func start() {
        guard !hotkeys.gestureIsIdle else { return }
        guard !quitting else { return hotkeys.resetGesture() }
        let trigger = store.settings.trigger
        lastRefusal = PressCheck.refusal(microphone: Permissions.microphone, trigger: trigger,
                                         wisprFlowRunning: Conflicts.wisprFlowRunning)
        if let refusal = lastRefusal { return refuse(refusal) }
        secureAtStart = Session.secureInput
        capture.preferBuiltInMic = store.settings.preferBuiltInMic
        do {
            try capture.start()
        } catch {
            Log.audio.failure("Microphone start", error)
            hotkeys.resetGesture()
            return show(.message("Microphone unavailable: \(error.localizedDescription)"))
        }
        isRecording = true
        onStateChange?()
        confirmWhenHeld()
    }

    /// A refusal that waits for a real hold leaves the gesture running until then, so a tap or
    /// an Fn shortcut ends it without a word.
    private func refuse(_ refusal: PressRefusal) {
        let decide = { [weak self] in
            guard let self, let notice = refusal.notice(after: self.hotkeys.gesture) else { return }
            self.hotkeys.resetGesture()
            self.show(.message(notice))
        }
        guard case .whenHeld = refusal else { return decide() }
        confirmWork?.cancel()
        let work = DispatchWorkItem(block: decide)
        confirmWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + hotkeys.gestureConfig.tapMax, execute: work)
    }

    /// Hands-free with nothing recording would swallow the next Escape and use up the next press.
    private func refuseHandsFree() {
        confirmWork?.cancel()
        let notice = lastRefusal?.notice(after: hotkeys.gesture)
        hotkeys.resetGesture()
        if let notice { show(.message(notice)) }
    }

    /// Sound and pill appear once the press is a real hold, so Fn shortcuts such as
    /// Fn+Delete stay silent. Audio is already being captured from the first moment.
    private func confirmWhenHeld() {
        confirmWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRecording, self.hotkeys.gestureIsHolding else { return }
            if self.store.settings.sounds { Sounds.start() }
            self.overlay.show(.listening(handsFree: false))
        }
        confirmWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + hotkeys.gestureConfig.tapMax, execute: work)
    }

    private func cancel() {
        guard isRecording else { return }
        confirmWork?.cancel()
        capture.cancel()
        isRecording = false
        overlay.show(.hidden)
        onStateChange?()
    }

    private func finish(atTimeLimit: Bool = false) {
        guard isRecording else { return }
        confirmWork?.cancel()
        let samples = capture.stop()
        isRecording = false
        onStateChange?()
        if store.settings.sounds { Sounds.stop() }
        let verdict = SpeechGate.verdict(samples)
        let hasSpeech = verdict == .speech
        overlay.show(hasSpeech ? engineState.waitingNotice.map(Overlay.State.status) ?? .processing : .hidden)
        guard hasSpeech else { return show(.message(verdict.notice ?? "No speech heard")) }

        let spoken = Spoken(app: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                            secureAtStart: secureAtStart, secureAtRelease: Session.secureInput, releasedAt: .now,
                            modelReady: engineState.isReady, atTimeLimit: atTimeLimit,
                            messagesAtRelease: messagesRaised)
        let previous = queue
        let style = AppStyle.forBundle(spoken.app)
        let corrections = correctionsNoticingReadProblem()
        pendingDictations += 1
        queue = Task { [engine] in
            defer { self.pendingDictations -= 1 }
            await previous?.value
            do {
                let raw = try await engine.transcribe(samples)
                let outcome = await Self.outcome(from: raw, corrections: corrections, style: style)
                guard !outcome.text.isEmpty else {
                    self.endProgress()
                    return self.show(.message(DictationText.emptyNotice(for: outcome, raw: raw, corrections: corrections)))
                }
                await self.deliver(outcome.text, spoken: spoken,
                                   raisesNotice: outcome.scratches > 0 || outcome.scratchNearMiss)
                if outcome.scratches > 0 {
                    self.noteUsed(.scratchThat)
                    self.show(.message(DictationText.scratchNotice(removed: outcome.scratches)))
                }
                if outcome.scratchNearMiss {
                    self.onScratchNearMiss?(self.messagesRaised != spoken.messagesAtRelease)
                }
            } catch let error as SpeechEngine.EngineError {
                Log.engine.failure("Transcription", error, withDescription: false)
                self.endProgress()
                self.show(.message(error.localizedDescription), important: true)
            } catch {
                Log.engine.failure("Transcription", error, withDescription: false)
                self.endProgress()
                self.show(.message("Transcription failed: \(error.localizedDescription)"), important: true)
            }
        }
    }

    /// Dictations that finish while Sauti quits are not pasted. Only one kept in history (Keep history
    /// on, not spoken under secure input) outlives the quit; the rest are lost, and so is one not ready
    /// within `QuitPlan.longestWait`, which the log counts.
    func quit(_ plan: QuitPlan) async {
        quitting = true
        let began = ContinuousClock.now
        for step in plan.steps {
            switch step {
            case .finishRecording:
                hotkeys.resetGesture()
                finish()
            case .awaitDictations:
                await awaitDictations(upTo: QuitPlan.longestWait)
            case .restoreClipboard:
                let wait = QuitPlan.restoreWait(
                    sinceLastPaste: TextInserter.lastPasteAt.map { $0.duration(to: .now) / .seconds(1) },
                    budgetLeft: QuitPlan.longestWait - began.duration(to: .now) / .seconds(1))
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                TextInserter.restorePendingNow()
            }
        }
    }

    private func awaitDictations(upTo seconds: Double) async {
        guard let queue else { return }
        guard await QuitPlan.wait(for: queue, atMost: seconds) else {
            return Log.engine.error("Quit before \(self.pendingDictations, privacy: .public) dictations finished")
        }
    }

    /// Keeps the text rules off the main actor, which runs the gesture actions and the pill.
    @concurrent
    private nonisolated static func outcome(from raw: String, corrections: Replacements, style: AppStyle) async
        -> TextPipeline.Outcome
    {
        let outcome = TextPipeline.run(raw, corrections: corrections, style: style)
        if outcome.scratches + outcome.scratchesLeftAsWords + outcome.doubledWordsRemoved > 0 || outcome.scratchNearMiss {
            Log.engine.info("""
                Text commands: scratch that \(outcome.scratches, privacy: .public) applied, \
                \(outcome.scratchesLeftAsWords, privacy: .public) left as words, \
                near miss \(outcome.scratchNearMiss, privacy: .public); \
                doubled words removed \(outcome.doubledWordsRemoved, privacy: .public)
                """)
        }
        return outcome
    }

    /// What was known about a dictation when its key was released or its time limit stopped it.
    private struct Spoken {
        let app: String?
        let secureAtStart: Bool
        let secureAtRelease: Bool
        let releasedAt: ContinuousClock.Instant
        let modelReady: Bool
        let atTimeLimit: Bool
        let messagesAtRelease: Int
    }

    /// The rules are checked after the clipboard and the cursor are read, and the paste follows
    /// without a wait, so a switch or a lock during the reads is seen. The pill stays until then.
    /// `raisesNotice`: a message about this dictation follows the paste, so no tip takes its place.
    private func deliver(_ text: String, spoken: Spoken, raisesNotice: Bool) async {
        await TextInserter.serially {
            await DeliveryPolicy.run(
                prepare: { await TextInserter.prepare() },
                facts: { self.facts(for: spoken) },
                insert: { prepared, secureInput in
                    self.paste(text, prepared, secureInput: secureInput)
                    self.offerTip(after: text,
                                  raisedMessage: raisesNotice || self.messagesRaised != spoken.messagesAtRelease)
                },
                hold: { reason, keepInHistory in self.hold(text, reason: reason, keepInHistory: keepInHistory) },
                drop: { self.dropAtLock() })
        }
    }

    private func facts(for spoken: Spoken) -> DeliveryFacts {
        DeliveryFacts(
            secureAtStart: spoken.secureAtStart, secureAtRelease: spoken.secureAtRelease,
            secureNow: Session.secureInput, screenLocked: Session.screenLocked, appAtRelease: spoken.app,
            appNow: NSWorkspace.shared.frontmostApplication?.bundleIdentifier, modelReadyAtRelease: spoken.modelReady,
            waited: spoken.releasedAt.duration(to: .now) / .seconds(1), quitting: quitting,
            stoppedAtTimeLimit: spoken.atTimeLimit)
    }

    private func paste(_ text: String, _ prepared: TextInserter.Prepared, secureInput: Bool) {
        let plan = TextInserter.commit(text, prepared, secureInput: secureInput, keyPresses: hotkeys.keyPresses)
        endProgress()
        if let notice = held.pasteReplaced() {
            overlay.withdraw(.held)
            show(.message(notice), important: true)
        }
        if plan.keepInHistory { addToHistory(text) }
        report(plan)
    }

    private func dropAtLock() {
        Log.engine.info("Dictation spoken under secure input dropped at the lock screen")
        endProgress()
        held.dropWhileAway()
    }

    private func hold(_ text: String, reason: HoldReason, keepInHistory: Bool) {
        Log.engine.info("Dictation held for Ctrl+Cmd+V: \(String(describing: reason), privacy: .public)")
        endProgress()
        let notice = DeliveryPolicy.notice(for: reason, secure: !keepInHistory)
        let atUnlock = reason == .screenLocked
        if let replaced = held.hold(text, secure: !keepInHistory, noticeAtUnlock: atUnlock ? notice : nil) {
            overlay.withdraw(.held)
            show(.message(replaced), important: true)
        }
        if keepInHistory { addToHistory(text) }
        onStateChange?()
        if !atUnlock, let notice { show(.message(notice), important: true, tag: .held) }
    }

    private func report(_ plan: ClipboardPlan) {
        let copied = plan.markers.contains(ClipboardPolicy.concealedType)
        if let message = plan.message { show(.message(message), important: true, tag: copied ? .copied : nil) }
        onStateChange?()
    }

    /// The processing pill goes, or gives way to a message on screen; level bars stay.
    private func endProgress() {
        if !isRecording { overlay.show(.hidden) }
    }

    /// Pass `important` only for a message about a dictation's text, or one said only once.
    private func show(_ state: Overlay.State, important: Bool = false, tag: PillTag? = nil) {
        if case .message = state { messagesRaised += 1 }
        overlay.show(state, important: important, tag: tag)
    }
}

/// One-time hints and tips (TipPlan); their ids are saved in settings.json.
extension DictationController {
    /// A feature the user has used gets no tip.
    func noteUsed(_ tip: TipPlan.Tip) {
        tips.used(tip)
        saveTips()
    }

    /// For "scratch that" said in a way that left it as words; shows once ever.
    func showCommandHint(raisedMessage: Bool) {
        guard let text = tips.commandHint(raisedMessage: raisedMessage) else { return }
        show(.message(text), important: true)
        saveTips()
    }

    fileprivate func offerReadyHint() {
        guard let text = tips.engineReady(hasWarnings: warningsShown(), trigger: store.settings.trigger) else { return }
        show(.message(text))
    }

    /// Runs after the dictation's own messages, so a tip never takes the place of one.
    fileprivate func offerTip(after text: String, raisedMessage: Bool) {
        if text.contains("\n") { tips.used(.newLine) }
        if let tip = tips.afterPaste(raisedMessage: raisedMessage),
           overlay.show(.message(tip.text(trigger: store.settings.trigger))) {
            tips.didShow(tip)
        }
        saveTips()
    }

    private func saveTips() {
        let shown = tips.shown
        guard shown != store.settings.tipsShown else { return }
        _ = store.update { $0.tipsShown = shown }
    }
}

enum Sounds {
    private static let startSound: NSSound? = { let s = NSSound(named: "Tink"); s?.volume = 0.25; return s }()
    private static let stopSound: NSSound? = { let s = NSSound(named: "Pop"); s?.volume = 0.2; return s }()

    static func start() { startSound?.stop(); startSound?.play() }
    static func stop() { stopSound?.stop(); stopSound?.play() }
}
