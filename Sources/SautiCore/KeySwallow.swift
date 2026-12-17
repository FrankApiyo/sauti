/// Keeps a key that Sauti took from the focused app for the whole press: its autorepeats
/// and its release are swallowed too, not only the first keyDown.
public struct KeySwallow: Sendable {
    private var held: Set<Int64> = []

    public init() {}

    /// Returns true when the keyDown must not reach the focused app. `taken` decides a key
    /// that is not already held; it is not asked for the repeats of a held key. Only a
    /// taken first press holds the key: when the app saw the press, it also gets the release.
    public mutating func keyDown(_ code: Int64, isRepeat: Bool, taken: () -> Bool) -> Bool {
        if isRepeat, held.contains(code) { return true }
        held.remove(code)
        guard taken() else { return false }
        if !isRepeat { held.insert(code) }
        return true
    }

    /// Forgets the held keys that `isDown` reports as up, for when releases may have been
    /// missed. A key still held keeps its repeats and its release swallowed.
    public mutating func forgetReleased(isDown: (Int64) -> Bool) {
        held = held.filter(isDown)
    }

    /// Returns true when the keyUp belongs to a held key, which it releases.
    public mutating func keyUp(_ code: Int64) -> Bool {
        held.remove(code) != nil
    }
}

/// The gesture event a fresh keyDown stands for. An autorepeat is none: the app already
/// saw the press it repeats, so an Escape held from before a recording does not cancel it.
public enum GestureKey {
    public static let escape: Int64 = 53, space: Int64 = 49

    public static func event(forKeyCode code: Int64, isRepeat: Bool, at time: Double) -> GestureEvent? {
        if isRepeat { return nil }
        return code == escape ? .escape(at: time) : .otherKeyDown(isSpace: code == space, at: time)
    }
}
