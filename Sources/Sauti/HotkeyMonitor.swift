import AppKit
import Carbon.HIToolbox
import CoreGraphics
import SautiCore

/// Watches the keyboard through a session event tap. Needs Accessibility permission, which also
/// lets it take keys from the focused app: Space and Escape while dictating, and Control+Command+V
/// always. While the tap is on, every key press on the Mac waits for its answer, so the tap and
/// the gesture's timer run on a thread of their own that never waits on the main thread.
final class HotkeyMonitor: @unchecked Sendable {
    /// Called on the main thread with the gesture's actions, in order.
    var onActions: (([GestureAction]) -> Void)?
    /// Called on the main thread.
    var onPasteLast: (() -> Void)?

    /// Guards everything below; the tap thread and the main thread both use it, each briefly.
    private let lock = NSRecursiveLock()
    private var router = KeyRouter()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var ticker: CFRunLoopTimer?
    /// The key that types "v" in the current layout. Text Input Sources must be read on the main thread.
    private var vKeyCode = Int64(kVK_ANSI_V)
    private var keyPressesToApps = 0
    /// The tap is retried every few seconds; a failure is logged once until it is created.
    private var tapFailureLogged = false
    /// Shows in the log whether CGEvent stamps share the uptime clock on this Mac.
    private var eventClockLogged = false
    private lazy var runLoop: CFRunLoop = Self.startTapThread()

    init() {
        let layoutChanged = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        DistributedNotificationCenter.default().addObserver(forName: layoutChanged, object: nil, queue: .main) {
            [weak self] _ in self?.readKeyboardLayout()
        }
    }

    var trigger: TriggerKey {
        get { locked { router.trigger } }
        set {
            locked {
                router.trigger = newValue
                updateTicker()
            }
        }
    }

    var gestureConfig: GestureConfig { locked { router.gesture.config } }
    var gestureIsIdle: Bool { locked { router.gesture.isIdle } }
    var gestureIsHolding: Bool { locked { router.gesture.isHolding } }
    var gesture: HotkeyGesture { locked { router.gesture } }

    func resetGesture() {
        locked {
            router.resetGesture()
            updateTicker()
        }
    }

    /// Key presses that reached an app since launch; when it changes, the user has typed.
    var keyPresses: Int { locked { keyPressesToApps } }

    var isRunning: Bool { locked { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false } }

    /// Call on the main thread.
    @discardableResult
    func start() -> Bool {
        readKeyboardLayout()
        return locked { createTap() }
    }

    /// Re-enables a tap the system switched off, for example after sleep, and
    /// recreates it if it cannot be re-enabled.
    func ensureEnabled() {
        locked {
            router.forgetReleased { CGEventSource.keyState(.combinedSessionState, key: CGKeyCode($0)) }
            guard let tap else { return }
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            guard !CGEvent.tapIsEnabled(tap: tap) else { return }
            if let source { CFRunLoopRemoveSource(runLoop, source, .commonModes) }
            CFMachPortInvalidate(tap)
            self.tap = nil
            source = nil
            createTap()
        }
    }

    /// A key release can be missed while the tap was off; compare with the real key state.
    func resync() {
        let actions = locked {
            let actions = router.resync(flags: CGEventSource.flagsState(.combinedSessionState),
                                        at: ProcessInfo.processInfo.systemUptime)
            updateTicker()
            return actions
        }
        send(actions)
    }

    private func readKeyboardLayout() {
        let code = Int64(KeyboardLayout.keyCode(for: "v", withCommand: true) ?? CGKeyCode(kVK_ANSI_V))
        locked { vKeyCode = code }
    }

    @discardableResult
    private func createTap() -> Bool {
        guard tap == nil else { return true }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            return monitor.handle(type: type, event: event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            if !tapFailureLogged { Log.hotkey.error("Keyboard event tap could not be created") }
            tapFailureLogged = true
            return false
        }
        tapFailureLogged = false
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        self.source = source
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        CFRunLoopWakeUp(runLoop)
        return true
    }

    /// Runs on the tap thread.
    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if event.getIntegerValueField(.eventSourceUserData) == TextInserter.syntheticEventMarker {
            return Unmanaged.passUnretained(event)
        }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let cause = type == .tapDisabledByTimeout ? "timeout" : "user input"
            Log.hotkey.info("Keyboard event tap switched off (\(cause, privacy: .public)); turning it on")
            ensureEnabled()
            resync()
            return Unmanaged.passUnretained(event)
        }
        let route = locked {
            let route = self.route(type, event)
            if route.reachesApp { keyPressesToApps += 1 }
            updateTicker()
            return route
        }
        send(route.actions)
        if route.pasteLast { DispatchQueue.main.async { [weak self] in self?.onPasteLast?() } }
        return route.swallow ? nil : Unmanaged.passUnretained(event)
    }

    private func route(_ type: CGEventType, _ event: CGEvent) -> KeyRoute {
        let now = ProcessInfo.processInfo.systemUptime
        if !eventClockLogged {
            eventClockLogged = true
            let stamp = Double(event.timestamp) / 1_000_000_000
            Log.hotkey.debug("First key event: stamp \(stamp, privacy: .public) s, uptime \(now, privacy: .public) s")
        }
        let time = EventTime.seconds(nanoseconds: event.timestamp, now: now)
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        switch type {
        case .flagsChanged:
            return router.flagsChanged(keyCode: code, flags: event.flags, at: time)
        case .keyDown:
            let repeating = event.getIntegerValueField(.keyboardEventAutorepeat) == 1
            return router.keyDown(code, flags: event.flags, isRepeat: repeating, at: time, vKeyCode: vKeyCode)
        case .keyUp:
            return router.keyUp(code)
        default:
            return KeyRoute()
        }
    }

    private func tick() {
        let actions = locked {
            let actions = router.tick(at: ProcessInfo.processInfo.systemUptime)
            updateTicker()
            return actions
        }
        send(actions)
    }

    /// The gesture's timer runs only while a press or a recording is open.
    private func updateTicker() {
        if router.gesture.isIdle {
            if let ticker { CFRunLoopTimerInvalidate(ticker) }
            ticker = nil
        } else if ticker == nil {
            let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 0.05, 0.05, 0, 0) {
                [weak self] _ in self?.tick()
            }
            CFRunLoopAddTimer(runLoop, timer, .commonModes)
            ticker = timer
        }
    }

    private func send(_ actions: [GestureAction]) {
        guard !actions.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in self?.onActions?(actions) }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static func startTapThread() -> CFRunLoop {
        final class Box: @unchecked Sendable { var loop: CFRunLoop? }
        let box = Box()
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            let loop = CFRunLoopGetCurrent()
            // A timer that never fires keeps the run loop running until the tap's source is added.
            let keepAlive = CFRunLoopTimerCreateWithHandler(nil, .greatestFiniteMagnitude, 0, 0, 0) { _ in }
            CFRunLoopAddTimer(loop, keepAlive, .commonModes)
            box.loop = loop
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Sauti keyboard tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return box.loop!
    }
}
