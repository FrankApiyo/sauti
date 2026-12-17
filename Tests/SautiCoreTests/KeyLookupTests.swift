import Carbon.HIToolbox
import Foundation
import Testing
@testable import SautiCore

/// Reads installed system layouts (read only: nothing is selected); a layout that is not
/// installed skips its case. Text Input Sources abort when used off the main thread.
@MainActor
private func layoutData(_ id: String) -> Data? {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
          let source = list.first, let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
    else { return nil }
    return Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
}

@MainActor
private func key(_ character: Character, withCommand: Bool, in data: Data) -> UInt16? {
    KeyLookup.keyCode(for: character, withCommand: withCommand, layoutData: data, keyboardType: UInt32(LMGetKbdType()))
}

@Suite @MainActor struct KeyLookupTests {
    @Test(.enabled { await layoutData("com.apple.keylayout.DVORAK-QWERTYCMD") != nil })
    func commandSwitchingLayoutFindsVOnTheQwertyKeyWhileCommandIsHeld() throws {
        let data = try #require(layoutData("com.apple.keylayout.DVORAK-QWERTYCMD"))
        #expect(key("v", withCommand: true, in: data) == UInt16(kVK_ANSI_V))
        #expect(key("v", withCommand: false, in: data) == UInt16(kVK_ANSI_Period))
    }

    @Test(.enabled { await layoutData("com.apple.keylayout.Dvorak") != nil })
    func plainDvorakKeepsVOnItsOwnKeyWithOrWithoutCommand() throws {
        let data = try #require(layoutData("com.apple.keylayout.Dvorak"))
        #expect(key("v", withCommand: true, in: data) == UInt16(kVK_ANSI_Period))
        #expect(key("v", withCommand: false, in: data) == UInt16(kVK_ANSI_Period))
    }

    @Test(.enabled { await layoutData("com.apple.keylayout.Russian") != nil })
    func nonLatinLayoutFindsVOnlyWhileCommandIsHeld() throws {
        let data = try #require(layoutData("com.apple.keylayout.Russian"))
        #expect(key("v", withCommand: true, in: data) == UInt16(kVK_ANSI_V))
        #expect(key("v", withCommand: false, in: data) == nil)
    }

    @Test(.enabled { await layoutData("com.apple.keylayout.US") != nil })
    func usLayoutFindsV() throws {
        let data = try #require(layoutData("com.apple.keylayout.US"))
        #expect(key("v", withCommand: true, in: data) == UInt16(kVK_ANSI_V))
    }
}
