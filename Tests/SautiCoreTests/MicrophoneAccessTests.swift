import Testing
@testable import SautiCore

@Suite struct MicrophoneAccessTests {
    /// The hotkey starts before the prompt is answered, so a press can come while it is open.
    @Test(arguments: [MicrophoneAccess.undecided, .denied])
    func aPressWithoutAccessShowsANotice(access: MicrophoneAccess) {
        #expect(access.pressNotice != nil)
    }

    @Test func aPressWithAccessShowsNoNotice() {
        #expect(MicrophoneAccess.granted.pressNotice == nil)
    }

    @Test(arguments: [(MicrophoneAccess.undecided, false), (.denied, true)])
    func theMenuWarningAsksOrOpensSettings(access: MicrophoneAccess, opensSettings: Bool) {
        #expect(access.warningOpensSettings == opensSettings)
    }
}
