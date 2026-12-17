import Testing
@testable import SautiCore

@Suite struct AwayPlanTests {
    /// A recording of an empty room must not be transcribed, so it is discarded, not stopped.
    @Test func anOpenRecordingIsCancelledWhenTheUserStepsAway() {
        #expect(AwayPlan.steps(gestureIdle: false, concealedCopyPending: false) == [.cancelRecording, .forgetSecureHeld])
    }

    @Test func withNothingRecordingOnlyASecretIsForgotten() {
        #expect(AwayPlan.steps(gestureIdle: true, concealedCopyPending: false) == [.forgetSecureHeld])
    }

    /// A secret copied for the user does not wait on the clipboard behind the lock screen.
    @Test func aConcealedCopyIsTakenOffTheClipboard() {
        #expect(AwayPlan.steps(gestureIdle: true, concealedCopyPending: true) == [.forgetSecureHeld, .restoreConcealedCopy])
        #expect(AwayPlan.steps(gestureIdle: true, concealedCopyPending: false) == [.forgetSecureHeld])
    }
}
