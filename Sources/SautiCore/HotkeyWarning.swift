/// Why the hotkey is off while Accessibility is allowed, as the menu reports it. The app turns
/// the keyboard tap back on by itself every few seconds, so no line offers a retry.
public enum HotkeyWarning: Equatable, Sendable {
    /// Input Monitoring is not allowed. macOS applies a new grant only after Sauti quits.
    case allowInputMonitoring
    /// Both permissions are allowed, but the tap is off. A grant made while Sauti was running
    /// takes effect only after a quit and reopen.
    case retrying

    /// Nil while the hotkey runs, or while Accessibility is off, which has its own line.
    /// `inputMonitoring` is asked only when the hotkey is off.
    public static func current(
        accessibility: Bool, tapRunning: Bool, inputMonitoring: @autoclosure () -> Bool
    ) -> HotkeyWarning? {
        guard accessibility, !tapRunning else { return nil }
        return inputMonitoring() ? .retrying : .allowInputMonitoring
    }

    public var menuLine: String {
        switch self {
        case .allowInputMonitoring: "Hotkey is off: allow Sauti under Input Monitoring, then quit and reopen Sauti…"
        case .retrying: "Hotkey is off: Sauti keeps trying to turn it on; if it stays off, quit and reopen Sauti"
        }
    }

    /// Whether a click on the line opens Input Monitoring in Privacy & Security.
    public var opensSettings: Bool {
        self == .allowInputMonitoring
    }
}
