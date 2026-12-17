/// Size and lifetime of the message pill, in points and seconds.
public enum NoticeLayout {
    /// Space around the text, both sides together.
    public static let padding = 40.0
    public static let screenMargin = 24.0

    /// Wide enough for the measured text, but never wider than the screen; longer text is truncated in the middle.
    public static func width(text: Double, screen: Double) -> Double {
        min(text.rounded(.up) + padding, screen - 2 * screenMargin)
    }

    /// Time to read the message, but at most 8 s so that a long one does not stay on screen for
    /// long; from 109 characters on, the cap cuts the reading time short.
    public static func duration(for message: String) -> Double {
        min(1.5 + 0.06 * Double(message.count), 8)
    }

    /// How long a message stays before a newer one may replace it.
    public static func minimumRead(for message: String) -> Double {
        min(duration(for: message), 3)
    }
}
