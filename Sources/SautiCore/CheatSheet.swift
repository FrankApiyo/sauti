/// The reference under "Voice commands & shortcuts" in the Sauti menu, for one trigger key.
public enum CheatSheet {
    public struct Section: Equatable, Sendable {
        public let title: String
        public let rows: [String]
    }

    public static let menuTitle = "Voice commands & shortcuts"
    public static let guideTitle = "Full guide…"
    public static let guideURL = "https://github.com/FrankApiyo/sauti#readme"
    public static let notCommands = "“No wait” and “I mean” stay as words"

    public static func sections(trigger: TriggerKey) -> [Section] {
        let key = trigger.label
        let fnSpace = trigger == .fn ? ["Hold \(key), then press Space: hands-free"] : []
        let keys = [
            "Hold \(key), speak, release: Sauti types at the cursor",
            "Double-tap \(key): hands-free; press \(key) again to stop",
        ] + fnSpace + [
            "Escape, while Sauti listens: cancel",
            "Control+Command+V: paste your last dictation again",
        ]
        let say = [
            "\(quoted(SpokenCommands.newLine)): line break",
            "\(quoted(SpokenCommands.newParagraph)): blank line",
            "\(quoted(SpokenCommands.scratchThat)): removes the sentence before it (pause, then say it on its own)",
            notCommands,
        ]
        return [
            Section(title: "Keys", rows: keys),
            Section(title: "Say", rows: say),
            Section(title: "Sauti removes", rows: [
                "“um”, “uh” and “erm”",
                "A word said twice: “I I” → “I” (only I, we, she, they, the, a)",
            ]),
        ]
    }

    /// The menu-bar icon's help text.
    public static func tooltip(trigger: TriggerKey, hasWarnings: Bool) -> String {
        hasWarnings ? "Sauti: open the menu to fix a warning"
            : "Sauti: hold \(trigger.label) to talk. Click for commands and settings."
    }

    private static func quoted(_ phrase: String) -> String { "“\(phrase)”" }
}
