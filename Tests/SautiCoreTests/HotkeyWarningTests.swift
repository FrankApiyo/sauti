import Testing
@testable import SautiCore

@Suite struct HotkeyWarningTests {
    @Test func aTapOffWithoutInputMonitoringOpensItsSettings() {
        let warning = HotkeyWarning.current(accessibility: true, tapRunning: false, inputMonitoring: false)
        #expect(warning == .allowInputMonitoring)
        #expect(warning?.opensSettings == true)
    }

    /// The app already turns the tap back on every few seconds, so a click would only repeat that.
    @Test func aTapOffWithBothPermissionsOffersNoClick() {
        let warning = HotkeyWarning.current(accessibility: true, tapRunning: false, inputMonitoring: true)
        #expect(warning == .retrying)
        #expect(warning?.opensSettings == false)
    }

    /// Without Accessibility the menu shows the Accessibility line instead.
    @Test(arguments: [(true, true, true), (true, true, false), (false, false, false), (false, false, true),
                      (false, true, false), (false, true, true)])
    func noLineWhileTheHotkeyRunsOrAccessibilityIsOff(accessibility: Bool, tapRunning: Bool, inputMonitoring: Bool) {
        #expect(HotkeyWarning.current(accessibility: accessibility, tapRunning: tapRunning,
                                      inputMonitoring: inputMonitoring) == nil)
    }

    /// The menu icon reads the warning on every state change; the permission check is a system call.
    @Test func inputMonitoringIsCheckedOnlyWhileTheHotkeyIsOff() {
        var checks = 0
        func granted() -> Bool {
            checks += 1
            return true
        }
        _ = HotkeyWarning.current(accessibility: true, tapRunning: true, inputMonitoring: granted())
        _ = HotkeyWarning.current(accessibility: false, tapRunning: false, inputMonitoring: granted())
        #expect(checks == 0)
        _ = HotkeyWarning.current(accessibility: true, tapRunning: false, inputMonitoring: granted())
        #expect(checks == 1)
    }

    @Test(arguments: [HotkeyWarning.allowInputMonitoring, .retrying])
    func noLineOffersAClickToRestart(warning: HotkeyWarning) {
        #expect(!warning.menuLine.localizedCaseInsensitiveContains("click"))
        #expect(!warning.menuLine.localizedCaseInsensitiveContains("restart"))
        #expect(warning.menuLine.contains("quit and reopen Sauti"))
    }
}
