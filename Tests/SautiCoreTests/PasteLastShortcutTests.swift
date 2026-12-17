import CoreGraphics
import Testing
@testable import SautiCore

@Suite struct PasteLastShortcutTests {
    private static let ansiV: Int64 = 9, dvorakV: Int64 = 47

    @Test func controlCommandVPastesTheLastTranscript() {
        #expect(PasteLastShortcut.matches(keyCode: 9, flags: [.maskControl, .maskCommand], vKeyCode: Self.ansiV))
    }

    /// Option and Shift variants belong to the focused app.
    @Test(arguments: [
        [.maskAlternate], [.maskShift], [.maskAlternate, .maskShift],
    ] as [CGEventFlags])
    func anExtraModifierLeavesTheShortcutToTheApp(extra: CGEventFlags) {
        let flags: CGEventFlags = [.maskControl, .maskCommand, extra]
        #expect(!PasteLastShortcut.matches(keyCode: 9, flags: flags, vKeyCode: Self.ansiV))
    }

    @Test(arguments: [[.maskControl], [.maskCommand], []] as [CGEventFlags])
    func aMissingModifierIsNotTheShortcut(flags: CGEventFlags) {
        #expect(!PasteLastShortcut.matches(keyCode: 9, flags: flags, vKeyCode: Self.ansiV))
    }

    /// Caps Lock, Fn (the default trigger) and the keypad bit do not change which shortcut it is.
    @Test(arguments: [[.maskAlphaShift], [.maskSecondaryFn], [.maskNumericPad]] as [CGEventFlags])
    func flagsThatAreNotModifierKeysAreIgnored(extra: CGEventFlags) {
        let flags: CGEventFlags = [.maskControl, .maskCommand, extra]
        #expect(PasteLastShortcut.matches(keyCode: 9, flags: flags, vKeyCode: Self.ansiV))
    }

    @Test func theKeyLabelledVInTheCurrentLayoutIsTheShortcut() {
        let flags: CGEventFlags = [.maskControl, .maskCommand]
        #expect(PasteLastShortcut.matches(keyCode: Self.dvorakV, flags: flags, vKeyCode: Self.dvorakV))
        #expect(!PasteLastShortcut.matches(keyCode: Self.ansiV, flags: flags, vKeyCode: Self.dvorakV))
    }

    @Test func theLayoutIsLookedUpOnlyWhenControlAndCommandAreHeld() {
        var lookups = 0
        func vKeyCode() -> Int64 {
            lookups += 1
            return Self.ansiV
        }
        let plain = PasteLastShortcut.matches(keyCode: 9, flags: [], vKeyCode: vKeyCode())
        let withOption = PasteLastShortcut.matches(
            keyCode: 9, flags: [.maskControl, .maskCommand, .maskAlternate], vKeyCode: vKeyCode())
        #expect(!plain && !withOption)
        #expect(lookups == 0)
        let shortcut = PasteLastShortcut.matches(
            keyCode: 9, flags: [.maskControl, .maskCommand], vKeyCode: vKeyCode())
        #expect(shortcut)
        #expect(lookups == 1)
    }
}
