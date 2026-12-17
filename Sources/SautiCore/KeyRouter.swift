import CoreGraphics

/// What the keyboard tap does with one event.
public struct KeyRoute: Equatable, Sendable {
    /// The event does not reach the focused app.
    public var swallow: Bool
    public var actions: [GestureAction]
    public var pasteLast: Bool
    /// A key press that reaches the focused app, where it may type or move the cursor.
    public var reachesApp: Bool

    public init(swallow: Bool = false, actions: [GestureAction] = [], pasteLast: Bool = false,
                reachesApp: Bool = false) {
        self.swallow = swallow
        self.actions = actions
        self.pasteLast = pasteLast
        self.reachesApp = reachesApp
    }
}

extension TriggerKey {
    /// The key code a flagsChanged event carries for this key.
    public var keyCode: Int64 {
        switch self {
        case .fn: 63
        case .rightOption: 61
        case .rightCommand: 54
        }
    }

    /// Right-hand modifiers are told apart from their left twins by device-specific bits
    /// (NX_DEVICERALTKEYMASK, NX_DEVICERCMDKEYMASK); the shared flags cover both sides.
    public func isDown(in flags: CGEventFlags) -> Bool {
        switch self {
        case .fn: flags.contains(.maskSecondaryFn)
        case .rightOption: flags.rawValue & 0x40 != 0
        case .rightCommand: flags.rawValue & 0x10 != 0
        }
    }
}

/// The keyboard tap's decisions. A key Sauti took keeps its repeats and release; Control+Command+V
/// is paste-last and never reaches the gesture; any other fresh key press goes to the gesture.
public struct KeyRouter: Sendable {
    /// Space locks hands-free only for Fn; Command or Option with Space is a shortcut. A new key
    /// ends the gesture: the old key's release is no longer seen.
    public var trigger: TriggerKey {
        didSet {
            gesture.config.spaceLocksHandsFree = trigger == .fn
            guard trigger != oldValue else { return }
            triggerDown = false
            gesture.reset()
        }
    }
    public private(set) var gesture: HotkeyGesture
    private var keys = KeySwallow()
    private var triggerDown = false

    public init(trigger: TriggerKey = .fn, config: GestureConfig = GestureConfig()) {
        self.trigger = trigger
        var config = config
        config.spaceLocksHandsFree = trigger == .fn
        gesture = HotkeyGesture(config: config)
    }

    public mutating func flagsChanged(keyCode: Int64, flags: CGEventFlags, at time: Double) -> KeyRoute {
        guard keyCode == trigger.keyCode else { return KeyRoute() }
        let down = trigger.isDown(in: flags)
        guard down != triggerDown else { return KeyRoute() }
        triggerDown = down
        return KeyRoute(actions: gesture.handle(down ? .triggerDown(at: time) : .triggerUp(at: time)).actions)
    }

    /// `vKeyCode`, the key that types "v" in the current layout, is read only for Control+Command.
    public mutating func keyDown(_ code: Int64, flags: CGEventFlags, isRepeat: Bool, at time: Double,
                                 vKeyCode: @autoclosure () -> Int64) -> KeyRoute {
        var gesture = self.gesture
        var actions: [GestureAction] = []
        var pasteLast = false
        let swallow = keys.keyDown(code, isRepeat: isRepeat) {
            if PasteLastShortcut.matches(keyCode: code, flags: flags, vKeyCode: vKeyCode()) {
                pasteLast = !isRepeat
                return true
            }
            guard let event = GestureKey.event(forKeyCode: code, isRepeat: isRepeat, at: time) else { return false }
            let output = gesture.handle(event)
            actions = output.actions
            return output.swallow
        }
        self.gesture = gesture
        return KeyRoute(swallow: swallow, actions: actions, pasteLast: pasteLast, reachesApp: !swallow)
    }

    public mutating func keyUp(_ code: Int64) -> KeyRoute {
        KeyRoute(swallow: keys.keyUp(code))
    }

    public mutating func tick(at time: Double) -> [GestureAction] {
        gesture.handle(.tick(at: time)).actions
    }

    /// A trigger release can be missed while the tap was off; `flags` is the real modifier state now.
    public mutating func resync(flags: CGEventFlags, at time: Double) -> [GestureAction] {
        guard triggerDown, !trigger.isDown(in: flags) else { return [] }
        triggerDown = false
        return gesture.handle(.triggerUp(at: time)).actions
    }

    /// Forgets the taken keys that `isDown` reports as up, for when releases may have been missed.
    public mutating func forgetReleased(isDown: (Int64) -> Bool) {
        keys.forgetReleased(isDown: isDown)
    }

    public mutating func resetGesture() {
        gesture.reset()
    }
}
