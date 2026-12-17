import AppKit
import ApplicationServices
import AVFAudio
import CoreGraphics
import SautiCore

enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    static func promptForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static var inputMonitoringGranted: Bool { CGPreflightListenEventAccess() }

    /// Asking first makes macOS list Sauti in the Input Monitoring pane, which then opens.
    static func askForInputMonitoring() {
        _ = CGRequestListenEventAccess()
        openSettings("Privacy_ListenEvent")
    }

    static func requestMicrophone() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    static var microphoneGranted: Bool { microphone == .granted }

    static var microphone: MicrophoneAccess {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .undetermined: .undecided
        default: .denied
        }
    }

    static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Things outside the app that stop the trigger key from working well.
enum Conflicts {
    private static let wisprFlowBundle = "com.electron.wispr-flow"

    static var wisprFlowRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: wisprFlowBundle).isEmpty
    }

    /// Asks Wispr Flow to quit as its own Quit would, so it can save its work.
    static func quitWisprFlow() {
        NSRunningApplication.runningApplications(withBundleIdentifier: wisprFlowBundle).forEach { _ = $0.terminate() }
    }

    /// The "Press 🌐 key to" setting; 0 means "Do Nothing". Unset means the system default, which acts.
    static var globeKeyDoesSomething: Bool {
        let value = UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int
        return value != 0
    }

    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
