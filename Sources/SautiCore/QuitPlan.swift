import Foundation

/// What Sauti does when asked to quit, in order.
public struct QuitPlan: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case finishRecording, awaitDictations, restoreClipboard
    }

    /// Empty when Sauti can quit at once.
    public let steps: [Step]

    /// Seconds a quit waits for dictations, inside the 5 s scripts/build-app.sh allows.
    public static let longestWait = 4.0

    public static func decide(recording: Bool, dictationsPending: Bool, restorePending: Bool) -> QuitPlan {
        let waits = recording || dictationsPending
        let steps: [Step] = (recording ? [.finishRecording] : []) + (waits ? [.awaitDictations] : [])
            + (waits || restorePending ? [.restoreClipboard] : [])
        return QuitPlan(steps: steps)
    }
}

extension QuitPlan {
    /// How long to wait before putting the clipboard back at quit, so an app that got Cmd+V
    /// `sinceLastPaste` seconds ago reads the dictation, not the user's clipboard. Never longer
    /// than `budgetLeft`.
    public static func restoreWait(sinceLastPaste: Double?, budgetLeft: Double) -> Double {
        guard let sinceLastPaste else { return 0 }
        return max(0, min(ClipboardPolicy.pasteRestoreDelay - sinceLastPaste, budgetLeft))
    }

    /// Waits for `task` for at most `seconds`; true when it finished in time. The task is not
    /// cancelled, and the wait does not end with it when the cap comes first.
    public static func wait(for task: Task<Void, Never>, atMost seconds: Double) async -> Bool {
        let once = ResumeOnce()
        return await withCheckedContinuation { continuation in
            Task {
                await task.value
                once.resume(continuation, with: true)
            }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                once.resume(continuation, with: false)
            }
        }
    }
}

private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false

    func resume(_ continuation: CheckedContinuation<Bool, Never>, with value: Bool) {
        lock.lock()
        let first = !resumed
        resumed = true
        lock.unlock()
        if first { continuation.resume(returning: value) }
    }
}
