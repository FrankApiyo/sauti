import CoreGraphics

/// Control+Command+V, matched on the key that types "v" in the current layout and on
/// exactly those two modifiers, so Option and Shift variants still reach the focused app.
public enum PasteLastShortcut {
    private static let modifierKeys: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]

    /// `vKeyCode` is evaluated only when Control and Command are the only modifiers held.
    public static func matches(keyCode: Int64, flags: CGEventFlags, vKeyCode: @autoclosure () -> Int64) -> Bool {
        flags.intersection(modifierKeys) == [.maskControl, .maskCommand] && keyCode == vKeyCode()
    }
}
