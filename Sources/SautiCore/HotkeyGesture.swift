/// The gesture's time limits, in seconds, and whether Space locks hands-free.
public struct GestureConfig: Sendable, Equatable {
    public var tapMax: Double
    public var doubleTapWindow: Double
    public var chordCancelWindow: Double
    public var maxDuration: Double
    /// Space while holding locks hands-free. With a Command or Option trigger, Space while
    /// holding is a shortcut such as Command+Space, so it is an ordinary other key.
    public var spaceLocksHandsFree: Bool

    public init(tapMax: Double = 0.25, doubleTapWindow: Double = 0.35, chordCancelWindow: Double = 1.0,
                maxDuration: Double = 600, spaceLocksHandsFree: Bool = true) {
        self.tapMax = tapMax
        self.doubleTapWindow = doubleTapWindow
        self.chordCancelWindow = chordCancelWindow
        self.maxDuration = maxDuration
        self.spaceLocksHandsFree = spaceLocksHandsFree
    }
}

public enum GestureEvent: Sendable, Equatable {
    case triggerDown(at: Double)
    case triggerUp(at: Double)
    case otherKeyDown(isSpace: Bool, at: Double)
    case escape(at: Double)
    case tick(at: Double)
}

public enum GestureAction: Sendable, Equatable {
    case startRecording
    case stopAndTranscribe
    /// The take reached `maxDuration` and was stopped without the user.
    case stopAtTimeLimit
    case cancel
    case enterHandsFree
}

public struct GestureOutput: Sendable, Equatable {
    public var actions: [GestureAction]
    public var swallow: Bool

    static let nothing = GestureOutput(actions: [], swallow: false)
    static func act(_ action: GestureAction, swallow: Bool = false) -> GestureOutput {
        GestureOutput(actions: [action], swallow: swallow)
    }
}

/// Turns raw trigger-key events into dictation actions.
///
/// Hold the trigger to talk; release to transcribe. Double-tap, or press Space
/// while holding when `spaceLocksHandsFree` is set, to lock hands-free; tap again
/// to stop. Escape cancels. Recording starts on the first press so no speech is
/// lost while a tap is being told apart from a hold.
public struct HotkeyGesture: Sendable {
    enum State: Sendable, Equatable {
        case idle
        case holding(since: Double)
        case tapPending(startedAt: Double, releasedAt: Double)
        case handsFree(since: Double, triggerHeld: Bool)
    }

    public internal(set) var config: GestureConfig
    private(set) var state: State = .idle

    public init(config: GestureConfig = GestureConfig()) {
        self.config = config
    }

    public var isIdle: Bool { state == .idle }

    public var isHolding: Bool {
        if case .holding = state { return true }
        return false
    }

    public mutating func reset() {
        state = .idle
    }

    public mutating func handle(_ event: GestureEvent) -> GestureOutput {
        switch event {
        case .triggerDown(let t): triggerDown(t)
        case .triggerUp(let t): triggerUp(t)
        case .otherKeyDown(let isSpace, let t): otherKey(isSpace: isSpace, at: t)
        case .escape: escape()
        case .tick(let t): tick(t)
        }
    }

    private mutating func triggerDown(_ t: Double) -> GestureOutput {
        switch state {
        case .idle:
            state = .holding(since: t)
            return .act(.startRecording)
        case .tapPending(let startedAt, let releasedAt):
            guard t - releasedAt <= config.doubleTapWindow else {
                state = .holding(since: t)
                return GestureOutput(actions: [.cancel, .startRecording], swallow: false)
            }
            state = .handsFree(since: startedAt, triggerHeld: true)
            return .act(.enterHandsFree)
        case .handsFree(_, triggerHeld: false):
            state = .idle
            return .act(.stopAndTranscribe)
        case .holding, .handsFree(_, triggerHeld: true):
            return .nothing
        }
    }

    private mutating func triggerUp(_ t: Double) -> GestureOutput {
        switch state {
        case .holding(let since):
            if t - since < config.tapMax {
                state = .tapPending(startedAt: since, releasedAt: t)
                return .nothing
            }
            state = .idle
            return .act(.stopAndTranscribe)
        case .handsFree(let since, triggerHeld: true):
            state = .handsFree(since: since, triggerHeld: false)
            return .nothing
        case .idle, .tapPending, .handsFree(_, triggerHeld: false):
            return .nothing
        }
    }

    private mutating func otherKey(isSpace: Bool, at t: Double) -> GestureOutput {
        switch state {
        case .holding(let since):
            if isSpace, config.spaceLocksHandsFree {
                state = .handsFree(since: since, triggerHeld: true)
                return .act(.enterHandsFree, swallow: true)
            }
            guard t - since < config.chordCancelWindow else { return .nothing }
            state = .idle
            return .act(.cancel)
        case .tapPending:
            state = .idle
            return .act(.cancel)
        case .idle, .handsFree:
            return .nothing
        }
    }

    private mutating func escape() -> GestureOutput {
        switch state {
        case .holding, .tapPending, .handsFree:
            state = .idle
            return .act(.cancel, swallow: true)
        case .idle:
            return .nothing
        }
    }

    private mutating func tick(_ t: Double) -> GestureOutput {
        switch state {
        case .tapPending(_, let releasedAt) where t - releasedAt > config.doubleTapWindow:
            state = .idle
            return .act(.cancel)
        case .holding(let since) where t - since > config.maxDuration,
             .handsFree(let since, _) where t - since > config.maxDuration:
            state = .idle
            return .act(.stopAtTimeLimit)
        default:
            return .nothing
        }
    }
}
