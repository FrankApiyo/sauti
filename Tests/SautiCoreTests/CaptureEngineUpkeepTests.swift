import Testing
@testable import SautiCore

@Suite struct CaptureEngineUpkeepTests {
    private typealias Step = CaptureEngineUpkeep.Step

    @Test func anEngineResetWhileIdleRebuildsAtOnce() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .engineReset, recording: false, engineBuilt: false) == .prepare)
    }

    @Test func anEngineResetWhileRecordingRestartsTheRecording() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .engineReset, recording: true, engineBuilt: false) == .restartRecording)
    }

    /// The default-input listener, the built-in mic toggle and wake all send `inputMayHaveChanged`.
    @Test func aPossibleInputChangeWhileIdlePreparesAtOnce() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .inputMayHaveChanged, recording: false, engineBuilt: true) == .prepare)
        #expect(upkeep.step(after: .inputMayHaveChanged, recording: false, engineBuilt: false) == .prepare)
    }

    @Test func aPossibleInputChangeWhileRecordingWaitsForTheRecordingToEnd() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .inputMayHaveChanged, recording: true, engineBuilt: true) == .none)
        #expect(upkeep.step(after: .recordingEnded, recording: false, engineBuilt: true) == .prepare)
        #expect(upkeep.step(after: .recordingEnded, recording: false, engineBuilt: true) == .none)
    }

    @Test func aRecordingThatEndsWithNothingPendingLeavesTheEngineAlone() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .recordingEnded, recording: false, engineBuilt: true) == .none)
    }

    /// A restart that failed mid-recording leaves no engine; it is rebuilt once the recording ends.
    @Test func aRecordingThatEndsWithNoEngineRebuildsIt() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .recordingEnded, recording: false, engineBuilt: false) == .prepare)
    }

    /// The end of a recording is handled after `stop()` returns, so a new press may come first.
    @Test func aPendingRebuildWaitsWhileANewRecordingHasAlreadyStarted() {
        var upkeep = CaptureEngineUpkeep()
        #expect(upkeep.step(after: .inputMayHaveChanged, recording: true, engineBuilt: true) == .none)
        #expect(upkeep.step(after: .recordingEnded, recording: true, engineBuilt: true) == .none)
        #expect(upkeep.step(after: .recordingEnded, recording: false, engineBuilt: true) == .prepare)
    }
}
