/// What Sauti does when the user steps away: the Mac sleeps, the screen locks, or another
/// user's session comes in front.
public enum AwayPlan {
    public enum Step: Equatable, Sendable {
        case cancelRecording
        case forgetSecureHeld
        /// Takes concealed text off the clipboard now, rather than at its deadline.
        case restoreConcealedCopy
    }

    /// An open recording is discarded, not transcribed: what it hears now is not meant for it.
    public static func steps(gestureIdle: Bool, concealedCopyPending: Bool) -> [Step] {
        (gestureIdle ? [] : [.cancelRecording]) + [.forgetSecureHeld]
            + (concealedCopyPending ? [.restoreConcealedCopy] : [])
    }
}
