/// Why a press of the trigger cannot start a recording, checked at each press. Wispr Flow also
/// listens to Fn and may have started after Sauti, for example at login.
public enum PressCheck {
    public static let wisprFlowNotice = "Wispr Flow is running and also uses Fn: quit it from Sauti's menu"

    public static func refusal(microphone: MicrophoneAccess, trigger: TriggerKey,
                               wisprFlowRunning: @autoclosure () -> Bool) -> PressRefusal? {
        if let notice = microphone.pressNotice { return .now(notice) }
        return trigger == .fn && wisprFlowRunning() ? .whenHeld(wisprFlowNotice) : nil
    }
}

public enum PressRefusal: Equatable, Sendable {
    /// Said at the press.
    case now(String)
    /// Said only once the press has lasted the tap time, so a tap or an Fn shortcut stays quiet.
    case whenHeld(String)

    /// The notice to show for the gesture as it stands: a hold, or a double tap or Fn+Space that
    /// locked hands-free, gets it; a tap or a shortcut does not.
    public func notice(after gesture: HotkeyGesture) -> String? {
        switch self {
        case .now(let notice): return notice
        case .whenHeld(let notice):
            switch gesture.state {
            case .holding, .handsFree: return notice
            case .idle, .tapPending: return nil
            }
        }
    }
}
