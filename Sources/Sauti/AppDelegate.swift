import AppKit
import SautiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private lazy var controller = DictationController(store: store, hotkeys: hotkeys)
    private let hotkeys = HotkeyMonitor()
    private var menu: StatusMenu?
    private var accessibilityPoll: Timer?
    private var iconRefresh: Timer?
    private var launched = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !anotherCopyIsRunning() else { return NSApp.terminate(nil) }
        launched = true
        let menu = StatusMenu(controller: controller, hotkeys: hotkeys)
        self.menu = menu
        controller.onStateChange = { [weak menu] in menu?.refreshIcon() }
        controller.warningsShown = { [weak menu] in menu?.hasWarnings ?? true }

        hotkeys.trigger = store.settings.trigger
        hotkeys.onActions = { [weak self] actions in MainActor.assumeIsolated { self?.controller.perform(actions) } }
        hotkeys.onPasteLast = { [weak self] in MainActor.assumeIsolated { self?.controller.pasteLast() } }

        Task { await controller.loadEngine() }
        startHotkeysWhenAllowed()
        Task {
            if await Permissions.requestMicrophone() { controller.prepareMicrophone() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.controller.userStepsAway() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hotkeys.ensureEnabled()
                self?.hotkeys.resync()
                if Permissions.microphoneGranted { self?.controller.prepareMicrophone() }
            }
        }
        workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { TextInserter.forgetLastInsertion() }
        }
        let locked = Notification.Name("com.apple.screenIsLocked")
        DistributedNotificationCenter.default().addObserver(forName: locked, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.controller.userStepsAway() }
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.controller.userStepsAway() }
        }
        let unlocked = Notification.Name("com.apple.screenIsUnlocked")
        DistributedNotificationCenter.default().addObserver(forName: unlocked, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.controller.screenUnlocked() }
        }
        workspace.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.controller.screenUnlocked() }
        }
        iconRefresh = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self, weak menu] _ in
            MainActor.assumeIsolated {
                menu?.reviveHotkeyIfOff()
                menu?.refreshIcon()
                if self?.controller.hasUnlockNotice == true, !Session.screenLocked { self?.controller.screenUnlocked() }
            }
        }
        announceConflicts()
    }

    /// Waits for dictations in progress and puts the user's clipboard back before quitting.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard launched else { return .terminateNow }
        let plan = QuitPlan.decide(recording: controller.isRecording,
                                   dictationsPending: controller.hasPendingDictations,
                                   restorePending: TextInserter.restoreIsPending)
        guard !plan.steps.isEmpty else { return .terminateNow }
        Task {
            await controller.quit(plan)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    private func announceConflicts() {
        guard store.settings.trigger == .fn else { return }
        if Conflicts.wisprFlowRunning {
            controller.showNotice(PressCheck.wisprFlowNotice)
        } else if Conflicts.globeKeyDoesSomething {
            controller.showNotice("Set Keyboard › \"Press 🌐 key to\" › Do Nothing (see Sauti's menu)")
        }
    }

    /// The event tap needs Accessibility; wait for the grant instead of asking for a restart.
    private func startHotkeysWhenAllowed() {
        if Permissions.accessibilityGranted, hotkeys.start() { return }
        Permissions.promptForAccessibility()
        accessibilityPoll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, Permissions.accessibilityGranted, self.hotkeys.start() else { return }
                timer.invalidate()
                self.menu?.refreshIcon()
            }
        }
    }

    private func anotherCopyIsRunning() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1
    }
}
