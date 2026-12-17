import Foundation
import Testing
@testable import SautiCore

@Suite struct CheatSheetTests {
    private func rows(_ title: String, trigger: TriggerKey = .fn) -> [String] {
        CheatSheet.sections(trigger: trigger).first { $0.title == title }?.rows ?? []
    }

    private func quoted(in rows: [String]) -> [String] {
        rows.flatMap { row in
            row.matches(of: /“([^”]+)”/).map { String($0.output.1) }
        }
    }

    private func process(_ text: String) -> String {
        TextPipeline.process(text, corrections: Replacements([]), style: .prose)
    }

    /// Every spoken command in the sheet, as the "Say" rows quote it; the last row is the note on non-commands.
    private var sheetCommands: [String] { quoted(in: rows("Say").filter { $0 != CheatSheet.notCommands }) }

    @Test func theSheetHasKeysThenSayThenWhatSautiRemoves() {
        #expect(CheatSheet.sections(trigger: .fn).map(\.title) == ["Keys", "Say", "Sauti removes"])
        #expect(rows("Say").last == CheatSheet.notCommands)
        #expect(CheatSheet.guideURL == "https://github.com/FrankApiyo/sauti#readme")
    }

    @Test(arguments: TriggerKey.allCases)
    func theKeyRowsNameTheCurrentTriggerAndNoOther(trigger: TriggerKey) throws {
        let keys = rows("Keys", trigger: trigger)
        try #require(keys.count >= 4)
        #expect(keys[0].hasPrefix("Hold \(trigger.label), speak, release"))
        #expect(keys[1].hasPrefix("Double-tap \(trigger.label)"))
        for other in TriggerKey.allCases where other != trigger {
            #expect(!keys.contains { $0.contains(other.label) })
        }
    }

    @Test(arguments: TriggerKey.allCases)
    func theSpaceRowShowsOnlyForFn(trigger: TriggerKey) {
        let spaceRows = rows("Keys", trigger: trigger).filter { $0.contains("Space") }
        #expect(spaceRows == (trigger == .fn ? ["Hold Fn (🌐), then press Space: hands-free"] : []))
    }

    @Test func theSheetListsExactlyTheSharedSpokenCommands() {
        #expect(sheetCommands == SpokenCommands.all)
    }

    /// The sheet must not teach a command the text rules do not carry out.
    @Test func everyCommandInTheSheetChangesTheText() {
        #expect(sheetCommands.count == SpokenCommands.all.count)
        for command in sheetCommands {
            let spoken = command.prefix(1).uppercased() + command.dropFirst()
            let result = process("Hello there. \(spoken). Good morning.")
            #expect(result.range(of: command, options: .caseInsensitive) == nil, "\(command): \(result)")
        }
    }

    @Test func theWordsTheNoteNamesStayAsWords() {
        let phrases = quoted(in: [CheatSheet.notCommands])
        #expect(phrases == ["No wait", "I mean"])
        let result = process("Pay 1,500, no wait, 900. I mean it.")
        for phrase in phrases {
            #expect(result.range(of: phrase, options: .caseInsensitive) != nil, "\(phrase): \(result)")
        }
    }

    @Test func everyFillerSautiRemovesIsRemoved() throws {
        let removes = rows("Sauti removes")
        try #require(removes.count == 2)
        let words = quoted(in: [removes[0]])
        #expect(!words.isEmpty)
        for word in words {
            let result = process("So \(word) we go.")
            #expect(result == "So we go.", "\(word): \(result)")
        }
    }

    @Test func theDoubledWordRowListsTheWordsSautiReducesToOne() throws {
        let removes = rows("Sauti removes")
        try #require(removes.count == 2)
        let row = removes[1]
        let listed = try #require(row.firstMatch(of: /\(only (.+)\)$/)).output.1
        #expect(listed.components(separatedBy: ", ") == Stutters.words)
        for word in Stutters.words {
            #expect(process("Yes \(word) \(word) plan works.") == "Yes \(word) plan works.", "\(word)")
        }
        let example = quoted(in: [row])
        try #require(example.count == 2)
        #expect(process("Yes \(example[0]) plan works.") == "Yes \(example[1]) plan works.")
    }

    @Test func theTooltipNamesTheKeyOrPointsToAWarning() {
        #expect(CheatSheet.tooltip(trigger: .rightOption, hasWarnings: false)
            == "Sauti: hold Right Option to talk. Click for commands and settings.")
        #expect(CheatSheet.tooltip(trigger: .rightOption, hasWarnings: true) == "Sauti: open the menu to fix a warning")
    }
}
