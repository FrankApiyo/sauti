/// What Sauti knows about a dictation when its text is ready.
public struct DeliveryFacts: Equatable, Sendable {
    public var secureAtStart: Bool
    public var secureAtRelease: Bool
    public var secureNow: Bool
    public var screenLocked: Bool
    /// The front app's bundle id at the key release and now.
    public var appAtRelease: String?
    public var appNow: String?
    public var modelReadyAtRelease: Bool
    /// Seconds from the key release to now, sleep included.
    public var waited: Double
    public var quitting: Bool
    /// The recording stopped at its time limit, not at the user's release.
    public var stoppedAtTimeLimit: Bool

    public init(secureAtStart: Bool = false, secureAtRelease: Bool = false, secureNow: Bool = false,
                screenLocked: Bool = false, appAtRelease: String? = nil, appNow: String? = nil,
                modelReadyAtRelease: Bool = true, waited: Double = 0, quitting: Bool = false,
                stoppedAtTimeLimit: Bool = false) {
        self.secureAtStart = secureAtStart
        self.secureAtRelease = secureAtRelease
        self.secureNow = secureNow
        self.screenLocked = screenLocked
        self.appAtRelease = appAtRelease
        self.appNow = appNow
        self.modelReadyAtRelease = modelReadyAtRelease
        self.waited = waited
        self.quitting = quitting
        self.stoppedAtTimeLimit = stoppedAtTimeLimit
    }
}

public enum HoldReason: Equatable, Sendable {
    case quitting, screenLocked, secureInput, timeLimit, appChanged, late
}

public enum Delivery: Equatable, Sendable {
    /// Insert at the cursor as ClipboardPolicy plans it for this secure-input state.
    case insert(secureInput: Bool)
    /// Leave the focused app alone and keep the text for Control+Command+V.
    case hold(HoldReason, keepInHistory: Bool)
    /// Text spoken under secure input whose screen is now locked: neither pasted nor kept.
    case drop
}

/// Where a finished dictation goes. Text is pasted only into the app that was in front at the key
/// release, while that app is still in front and the screen is unlocked, and never after the time
/// limit stopped the take; anything else waits for an explicit Control+Command+V. Text spoken under
/// secure input is never kept in history, and is dropped rather than held behind the lock screen.
public enum DeliveryPolicy {
    /// How long after the key release a dictation that waited for the speech model may still be pasted.
    public static let lateAfter = 15.0

    public static func decide(_ facts: DeliveryFacts) -> Delivery {
        let securedWhileSpoken = facts.secureAtStart || facts.secureAtRelease
        let keep = !securedWhileSpoken
        if facts.quitting { return .hold(.quitting, keepInHistory: keep) }
        if facts.screenLocked { return securedWhileSpoken ? .drop : .hold(.screenLocked, keepInHistory: true) }
        if securedWhileSpoken, !facts.secureNow { return .hold(.secureInput, keepInHistory: false) }
        if facts.stoppedAtTimeLimit { return .hold(.timeLimit, keepInHistory: keep) }
        if facts.appNow != facts.appAtRelease { return .hold(.appChanged, keepInHistory: keep) }
        if !facts.modelReadyAtRelease, facts.waited > lateAfter { return .hold(.late, keepInHistory: keep) }
        return .insert(secureInput: facts.secureNow)
    }

    /// The pill for a held dictation; nil while Sauti quits. Control+Command+V copies a `secure`
    /// text rather than pasting it.
    public static func notice(for reason: HoldReason, secure: Bool) -> String? {
        let what: String
        switch reason {
        case .quitting: return nil
        case .screenLocked, .late: what = "Dictation ready"
        case .secureInput: what = "Secure input was on while you spoke"
        case .appChanged: what = "You switched apps"
        case .timeLimit: what = "Recording stopped at its 10-minute limit"
        }
        return what + (secure ? ": press Ctrl+Cmd+V to copy it" : ": press Ctrl+Cmd+V to paste it")
    }
}
