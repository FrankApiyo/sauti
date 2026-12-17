import CoreServices
import Foundation

/// Finds the key that types a character in a keyboard layout's 'uchr' data. With
/// `withCommand`, the lookup holds Command, as layouts such as "Dvorak - QWERTY ⌘" switch
/// keys while it is down.
public enum KeyLookup {
    /// Carbon's `cmdKey >> 8`, the Command bit of UCKeyTranslate's modifier state.
    private static let commandState: UInt32 = 0x01

    public static func keyCode(for character: Character, withCommand: Bool, layoutData: Data, keyboardType: UInt32)
        -> UInt16?
    {
        let modifiers = withCommand ? commandState : 0
        return layoutData.withUnsafeBytes { bytes -> UInt16? in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            for code in UInt16(0)..<128 {
                var dead: UInt32 = 0
                var length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), modifiers, keyboardType,
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
                if status == noErr, length == 1, let scalar = UnicodeScalar(chars[0]), Character(scalar) == character {
                    return code
                }
            }
            return nil
        }
    }
}
