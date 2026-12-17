/// The time, in seconds since boot, at which a key event is handled.
///
/// A key event can be read later than the key moved. The event's own stamp is used when
/// it is greater than 0, not later than `now` and at most `maxLag` before it; any other
/// stamp is not trusted and the event is handled at `now`.
public enum EventTime {
    /// Longer than any delay in reading key events seen so far (about 1 s), and far shorter
    /// than the gap a stamp from a slower clock would show.
    public static let maxLag = 5.0

    public static func seconds(stamped: Double, now: Double) -> Double {
        stamped > 0 && stamped <= now && now - stamped <= maxLag ? stamped : now
    }

    /// A CGEvent's timestamp, which counts nanoseconds since boot, as NSEvent reads it.
    public static func seconds(nanoseconds: UInt64, now: Double) -> Double {
        seconds(stamped: Double(nanoseconds) / 1_000_000_000, now: now)
    }
}
