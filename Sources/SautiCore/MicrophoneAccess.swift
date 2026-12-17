/// The microphone permission as the app reacts to it.
public enum MicrophoneAccess: Equatable, Sendable {
    case granted
    /// The system prompt has not been answered yet.
    case undecided
    case denied

    /// The pill for a press that cannot record; nil when recording is allowed.
    public var pressNotice: String? {
        switch self {
        case .granted: nil
        case .undecided: "Allow the microphone to dictate: answer the system prompt"
        case .denied: "Microphone access is off: allow Sauti in Privacy & Security"
        }
    }

    /// Whether the menu's warning opens Privacy & Security. While undecided, Sauti is not
    /// listed there yet, so the warning asks with the system prompt instead.
    public var warningOpensSettings: Bool {
        self == .denied
    }
}
