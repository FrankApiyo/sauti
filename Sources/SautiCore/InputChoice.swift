/// The input to record from under "Use built-in mic when headphones are Bluetooth".
public enum InputChoice<Device: Equatable & Sendable>: Equatable, Sendable {
    case systemDefault
    case builtIn(Device)
    /// The built-in mic would replace Bluetooth headphones, but the lid is closed, which
    /// disconnects that mic in hardware, so the default input stays.
    case systemDefaultLidClosed

    /// The closures are called only when the answer depends on them.
    public static func choose(
        preferBuiltIn: Bool, defaultIsBluetooth: () -> Bool, builtIn: () -> Device?, lidClosed: () -> Bool
    ) -> InputChoice {
        guard preferBuiltIn, defaultIsBluetooth(), let device = builtIn() else { return .systemDefault }
        return lidClosed() ? .systemDefaultLidClosed : .builtIn(device)
    }

    /// The device to set on the engine; nil records from the system default input.
    public var device: Device? {
        guard case .builtIn(let device) = self else { return nil }
        return device
    }

    public var menuTitle: String {
        let title = "Use built-in mic when headphones are Bluetooth"
        return self == .systemDefaultLidClosed ? title + " (not while the lid is closed)" : title
    }
}
