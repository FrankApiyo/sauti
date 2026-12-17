import AppKit
import SautiCore
import ServiceManagement

/// The menu-bar icon and its menu, rebuilt each time it opens so it always shows current state.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let controller: DictationController
    private let hotkeys: HotkeyMonitor
    private lazy var commandsOpened = MenuOpenWatcher { [weak self] in self?.controller.noteUsed(.menu) }

    init(controller: DictationController, hotkeys: HotkeyMonitor) {
        self.controller = controller
        self.hotkeys = hotkeys
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refreshIcon()
    }

    func refreshIcon() {
        let warning = hasWarnings
        let name = controller.isRecording ? "waveform.circle.fill"
            : warning ? "exclamationmark.triangle"
            : controller.engineState.isReady ? "waveform" : "hourglass"
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Sauti")
        item.button?.toolTip = CheatSheet.tooltip(trigger: controller.store.settings.trigger, hasWarnings: warning)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let settings = controller.store.settings
        menu.addItem(engineStatusItem(trigger: settings.trigger))
        warnings().forEach(menu.addItem)
        menu.addItem(.separator())

        let pasteLast = action("Paste last transcript", key: "v") { [weak self] in self?.controller.pasteLast() }
        pasteLast.keyEquivalentModifierMask = [.control, .command]
        menu.addItem(pasteLast)
        menu.addItem(historyMenu())
        menu.addItem(commandsMenu(trigger: settings.trigger))
        menu.addItem(.separator())

        menu.addItem(triggerMenu(current: settings.trigger))
        menu.addItem(toggle("Sounds", settings.sounds) { $0.sounds.toggle() })
        let input = AudioDevices.inputChoice(preferBuiltIn: settings.preferBuiltInMic)
        let builtInMic = action(input.menuTitle) { [weak self] in
            self?.controller.updateSettings { $0.preferBuiltInMic.toggle() }
            if Permissions.microphoneGranted { self?.controller.prepareMicrophone() }
        }
        builtInMic.state = settings.preferBuiltInMic ? .on : .off
        menu.addItem(builtInMic)
        menu.addItem(toggle("Keep history", settings.keepHistory) { [weak self] in
            $0.keepHistory.toggle()
            self?.controller.setKeepHistory($0.keepHistory)
        })
        menu.addItem(loginItem())
        menu.addItem(.separator())

        menu.addItem(action("Edit word list…") { [weak self] in self?.open(self?.controller.store.vocabularyURL) })
        menu.addItem(action("Edit corrections…") { [weak self] in self?.open(self?.controller.store.correctionsURL) })
        menu.addItem(action("Reload word list and corrections") { [weak self] in
            Task { await self?.controller.reloadWords() }
        })
        menu.addItem(.separator())
        menu.addItem(action("Quit Sauti", key: "q") { NSApp.terminate(nil) })
    }

    /// Turns the keyboard tap back on when it is off although Accessibility is granted.
    func reviveHotkeyIfOff() {
        guard Permissions.accessibilityGranted, !hotkeys.isRunning else { return }
        hotkeys.ensureEnabled()
        if !hotkeys.isRunning { hotkeys.start() }
        hotkeys.resync()
        refreshIcon()
    }

    var hasWarnings: Bool {
        controller.engineState.hasFailed || !Permissions.accessibilityGranted || !Permissions.microphoneGranted
            || (controller.store.settings.trigger == .fn && (Conflicts.wisprFlowRunning || Conflicts.globeKeyDoesSomething))
            || hotkeyWarning != nil
            || controller.store.readProblemNotice != nil
    }

    private func warnings() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if let notice = controller.store.readProblemNotice { items.append(disabled("⚠ " + notice)) }
        if !Permissions.accessibilityGranted {
            items.append(action("⚠ Allow Accessibility (needed for the hotkey and paste)…") {
                Permissions.promptForAccessibility()
                Permissions.openSettings("Privacy_Accessibility")
            })
        }
        if !Permissions.microphoneGranted {
            items.append(action("⚠ Allow microphone access…") { [weak self] in self?.askForMicrophone() })
        }
        if controller.store.settings.trigger == .fn {
            if Conflicts.wisprFlowRunning {
                items.append(action("⚠ Quit Wispr Flow (it also uses Fn)") { Conflicts.quitWisprFlow() })
            }
            if Conflicts.globeKeyDoesSomething {
                items.append(action("⚠ Set \"Press 🌐 key to\" to Do Nothing…") { Conflicts.openKeyboardSettings() })
            }
        }
        if let warning = hotkeyWarning {
            let title = "⚠ " + warning.menuLine
            items.append(warning.opensSettings ? action(title) { Permissions.askForInputMonitoring() } : disabled(title))
        }
        return items
    }

    private var hotkeyWarning: HotkeyWarning? {
        HotkeyWarning.current(accessibility: Permissions.accessibilityGranted, tapRunning: hotkeys.isRunning,
                              inputMonitoring: Permissions.inputMonitoringGranted)
    }

    private func askForMicrophone() {
        guard !Permissions.microphone.warningOpensSettings else { return Permissions.openSettings("Privacy_Microphone") }
        Task { [weak self] in
            if await Permissions.requestMicrophone() { self?.controller.prepareMicrophone() }
            self?.refreshIcon()
        }
    }

    private func engineStatusItem(trigger: TriggerKey) -> NSMenuItem {
        let line = EngineStatus.menuLine(engine: controller.engineState, wordList: controller.wordListState,
                                         trigger: trigger.label)
        guard EngineStatus.offersRetry(engine: controller.engineState, wordList: controller.wordListState)
        else { return disabled(line) }
        return action(line) { [weak self] in self?.controller.retryEngine() }
    }

    private func historyMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Recent", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let items = controller.history.items
        if controller.history.problem != nil { sub.addItem(disabled("⚠ history.json problem (see the log)")) }
        if items.isEmpty { sub.addItem(disabled("Nothing yet")) }
        for entry in items.prefix(10) {
            sub.addItem(action(DictationText.recentTitle(entry.text)) { TextInserter.copy(entry.text) })
        }
        if controller.history.hasAnythingToClear || controller.hasHeldDictation {
            sub.addItem(.separator())
            sub.addItem(action("Clear history") { [weak self] in self?.controller.clearHistory() })
        }
        parent.submenu = sub
        return parent
    }

    /// Rows are disabled, so they read as reference, not as actions; VoiceOver still reads them.
    private func commandsMenu(trigger: TriggerKey) -> NSMenuItem {
        let parent = NSMenuItem(title: CheatSheet.menuTitle, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.delegate = commandsOpened
        for section in CheatSheet.sections(trigger: trigger) {
            sub.addItem(.sectionHeader(title: section.title))
            section.rows.forEach { sub.addItem(disabled($0)) }
        }
        sub.addItem(.separator())
        sub.addItem(action(CheatSheet.guideTitle) {
            if let url = URL(string: CheatSheet.guideURL) { NSWorkspace.shared.open(url) }
        })
        parent.submenu = sub
        return parent
    }

    private func triggerMenu(current: TriggerKey) -> NSMenuItem {
        let parent = NSMenuItem(title: "Hold to talk: \(current.label)", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for key in TriggerKey.allCases {
            let entry = action(key.label) { [weak self] in
                self?.controller.changeTrigger(to: key)
                self?.refreshIcon()
            }
            entry.state = key == current ? .on : .off
            sub.addItem(entry)
        }
        parent.submenu = sub
        return parent
    }

    private func loginItem() -> NSMenuItem {
        let service = SMAppService.mainApp
        let entry = action("Open at login") {
            do {
                if service.status == .enabled { try service.unregister() } else { try service.register() }
            } catch {
                Log.login.failure("Open at login change", error)
                SMAppService.openSystemSettingsLoginItems()
            }
        }
        entry.state = service.status == .enabled ? .on : .off
        return entry
    }

    private func toggle(_ title: String, _ on: Bool, change: @escaping (inout Settings) -> Void) -> NSMenuItem {
        let entry = action(title) { [weak self] in self?.controller.updateSettings(change) }
        entry.state = on ? .on : .off
        return entry
    }

    private func open(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        return entry
    }

    private func action(_ title: String, key: String = "", _ handler: @escaping () -> Void) -> NSMenuItem {
        let entry = ClosureMenuItem(title: title, keyEquivalent: key, handler: handler)
        return entry
    }
}

private final class MenuOpenWatcher: NSObject, NSMenuDelegate {
    private let onOpen: () -> Void

    init(onOpen: @escaping () -> Void) {
        self.onOpen = onOpen
    }

    func menuWillOpen(_ menu: NSMenu) { onOpen() }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}
