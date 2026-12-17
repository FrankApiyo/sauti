/// Decides when the capture engine is rebuilt, so that a device change is absorbed while
/// idle and not at the next press, where a cold engine takes 350 ms to 1 s and clips the
/// first words.
public struct CaptureEngineUpkeep: Sendable {
    public enum Event: Sendable {
        /// The engine reported a configuration change and was discarded.
        case engineReset
        /// The default input, the built-in mic preference or a wake may call for another device.
        case inputMayHaveChanged
        /// A recording was stopped or cancelled.
        case recordingEnded
    }

    public enum Step: Equatable, Sendable {
        case none
        /// Build and prepare the engine for the right device without starting it.
        case prepare
        /// Build the engine for the right device and start it, keeping the recording.
        case restartRecording
    }

    /// A possible input change arrived while recording; it is applied once the recording ends.
    private var deferred = false

    public init() {}

    public mutating func step(after event: Event, recording: Bool, engineBuilt: Bool) -> Step {
        switch event {
        case .engineReset:
            return recording ? .restartRecording : .prepare
        case .inputMayHaveChanged:
            guard !recording else {
                deferred = true
                return .none
            }
            return .prepare
        case .recordingEnded:
            guard !recording else { return .none }
            defer { deferred = false }
            return deferred || !engineBuilt ? .prepare : .none
        }
    }
}
