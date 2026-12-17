import Foundation

/// How finished text should look in the app it lands in.
public enum AppStyle: Sendable, Equatable {
    case prose, chat, terminal

    private static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm",
    ]
    private static let chats: Set<String> = [
        "com.tinyspeck.slackmacgap", "net.whatsapp.WhatsApp", "com.apple.MobileSMS", "com.hnc.Discord",
        "ru.keepcoder.Telegram", "com.microsoft.teams2", "org.whispersystems.signal-desktop",
    ]

    public static func forBundle(_ id: String?) -> AppStyle {
        guard let id else { return .prose }
        if terminals.contains(id) { return .terminal }
        if chats.contains(id) { return .chat }
        return .prose
    }

    /// Terminal input is commands, which are mostly lowercase, so the rules leave a capital out there.
    public var capitalizesSentenceStarts: Bool { self != .terminal }

    /// Chat messages and terminal input drop the full stop of a single sentence,
    /// but not the dot of a closing dotted abbreviation ("a.m.", "e.g.").
    /// Terminal input is one line, because a pasted line break can run the command before it.
    public func finish(_ text: String) -> String {
        let text = self == .terminal ? Self.joiningLines(text) : text
        guard self == .chat || self == .terminal, !text.contains("\n"), text.hasSuffix("."), !text.hasSuffix(".."),
              text.range(of: #"\.\p{L}\.$"#, options: .regularExpression) == nil
        else { return text }
        let sentenceEnds = text.matches(of: /[.!?](\s|$)/).count
        return sentenceEnds == 1 ? String(text.dropLast()) : text
    }

    private static func joiningLines(_ text: String) -> String {
        text.replacingOccurrences(of: #"[ \t]*(?:\R[ \t]*)+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}
