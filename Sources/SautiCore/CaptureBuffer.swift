import Foundation

/// The samples of one recording, appended from the audio thread and started, taken or
/// discarded by the caller. `take()` hands the recording over and keeps no copy, so a
/// finished dictation's audio is not held in memory until the next one.
public final class CaptureBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var capturing = false

    public init() {}

    public var isCapturing: Bool { lock.withLock { capturing } }

    var count: Int { lock.withLock { samples.count } }
    var capacity: Int { lock.withLock { samples.capacity } }

    /// Empties the buffer and accepts samples from now on.
    public func begin() {
        lock.withLock {
            samples = []
            capturing = true
        }
    }

    /// Adds samples while capturing. Returns false when they were dropped.
    @discardableResult
    public func append(_ chunk: [Float]) -> Bool {
        lock.withLock {
            guard capturing else { return false }
            samples.append(contentsOf: chunk)
            return true
        }
    }

    /// Stops accepting samples and returns the recording, leaving the buffer empty.
    public func take() -> [Float] {
        lock.withLock {
            capturing = false
            defer { samples = [] }
            return samples
        }
    }

    /// Stops accepting samples and drops the recording.
    public func discard() {
        lock.withLock {
            capturing = false
            samples = []
        }
    }
}
