import AppKit
import AVFAudio
import CoreAudio
import Foundation
import IOKit
import SautiCore

/// Captures the microphone as 16 kHz mono floats. One engine is kept and paused between
/// dictations: pausing releases the mic (no privacy indicator) yet restarts in ~150 ms.
final class AudioCapture {
    static let sampleRate = MonoConverter.sampleRate

    var onLevel: ((Float) -> Void)?
    /// Called on the main queue when the input device went away and could not be reopened.
    var onDeviceLost: (() -> Void)?
    var preferBuiltInMic = true

    private var engine: AVAudioEngine?
    private var engineDevice: AudioDeviceID?
    private var converter: MonoConverter?
    private let recording = CaptureBuffer()
    private var configObserver: NSObjectProtocol?
    private var upkeep = CaptureEngineUpkeep()
    private var followsDefaultInput = false
    private var screenObserver: NSObjectProtocol?

    /// Builds the engine for the right device ahead of the next dictation. Call it again when
    /// the input may have changed; from the first call it also follows the default input.
    func prepare() {
        followDefaultInput()
        update(after: .inputMayHaveChanged)
    }

    func start() throws {
        recording.begin()
        do {
            try ensureEngine()
            converter?.reset()
            try engine?.start()
        } catch {
            recording.discard()
            discardEngine()
            throw error
        }
        followDefaultInput()
    }

    func stop() -> [Float] {
        engine?.pause()
        defer { updateAfterRecording() }
        return recording.take()
    }

    func cancel() {
        engine?.pause()
        recording.discard()
        updateAfterRecording()
    }

    /// Starts at the first `prepare()` or, when the mic was allowed after launch, the first recording.
    /// With an external display, closing or opening the lid changes the screens and decides whether
    /// the built-in mic can be used.
    private func followDefaultInput() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.update(after: .inputMayHaveChanged) }
        }
        guard !followsDefaultInput else { return }
        followsDefaultInput = AudioDevices.observeDefaultInput { [weak self] in self?.update(after: .inputMayHaveChanged) }
    }

    private func ensureEngine() throws {
        let wanted = AudioDevices.inputChoice(preferBuiltIn: preferBuiltInMic).device
        guard engine == nil || engineDevice != wanted else { return }
        discardEngine()

        let engine = AVAudioEngine()
        if let wanted { AudioDevices.setInput(wanted, on: engine) }
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard let converter = MonoConverter(from: inFormat) else { throw CaptureError.noInput }

        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
            guard let self, let chunk = converter.convert(buffer), self.recording.append(chunk) else { return }
            let level = Self.level(chunk)
            DispatchQueue.main.async { self.onLevel?(level) }
        }
        engine.prepare()
        self.engine = engine
        self.converter = converter
        engineDevice = wanted
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.handleDeviceChange() }
    }

    /// The input device changed. Idle: rebuild at once, ready for the next press. Recording:
    /// keep what was captured and carry on with the new device.
    private func handleDeviceChange() {
        discardEngine()
        update(after: .engineReset)
    }

    /// Runs after `stop()` returns, so the caller gets the recording before any rebuild.
    private func updateAfterRecording() {
        DispatchQueue.main.async { [weak self] in self?.update(after: .recordingEnded) }
    }

    private func update(after event: CaptureEngineUpkeep.Event) {
        switch upkeep.step(after: event, recording: recording.isCapturing, engineBuilt: engine != nil) {
        case .none:
            return
        case .prepare:
            do {
                try ensureEngine()
            } catch {
                Log.audio.failure("Microphone prepare", error)
            }
        case .restartRecording:
            do {
                try ensureEngine()
                try engine?.start()
            } catch {
                Log.audio.failure("Microphone restart after a device change", error)
                onDeviceLost?()
            }
        }
    }

    private func discardEngine() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        converter = nil
        engineDevice = nil
    }

    /// 0…1 loudness for the on-screen meter.
    private static func level(_ chunk: [Float]) -> Float {
        guard !chunk.isEmpty else { return 0 }
        let rms = (chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count)).squareRoot()
        let db = 20 * log10(max(rms, 1e-6))
        return min(1, max(0, (db + 55) / 45))
    }

    enum CaptureError: LocalizedError {
        case noInput
        var errorDescription: String? { "No microphone available" }
    }
}

enum AudioDevices {
    static func inputChoice(preferBuiltIn: Bool) -> InputChoice<AudioDeviceID> {
        InputChoice.choose(
            preferBuiltIn: preferBuiltIn,
            defaultIsBluetooth: { defaultInput().map(isBluetooth) ?? false },
            builtIn: { allDevices().first { transport($0) == kAudioDeviceTransportTypeBuiltIn && hasInput($0) } },
            lidClosed: lidClosed)
    }

    /// False on a Mac without a lid, or when the state cannot be read.
    private static func lidClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(root) }
        let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return state?.takeRetainedValue() as? Bool ?? false
    }

    /// Calls `handler` on the main queue each time the system default input changes, for the
    /// life of the process. There is no removal: from Swift, each call wraps the closure in a new
    /// block, so `AudioObjectRemovePropertyListenerBlock` never matches the one added.
    static func observeDefaultInput(_ handler: @escaping () -> Void) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in handler() } == noErr
    }

    static func setInput(_ device: AudioDeviceID, on engine: AVAudioEngine) {
        guard let unit = engine.inputNode.audioUnit else { return }
        var id = device
        AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                             &id, UInt32(MemoryLayout<AudioDeviceID>.size))
    }

    private static func defaultInput() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        return get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, &id) ? id : nil
    }

    private static func isBluetooth(_ device: AudioDeviceID) -> Bool {
        let t = transport(device)
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }

    private static func transport(_ device: AudioDeviceID) -> UInt32 {
        var t = UInt32(0)
        return get(device, kAudioDevicePropertyTransportType, &t) ? t : 0
    }

    private static func hasInput(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                                 mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func allDevices() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(0)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func get(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout UInt32) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr
    }
}
