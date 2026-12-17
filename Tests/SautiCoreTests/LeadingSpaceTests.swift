import Foundation
import Testing
@testable import SautiCore

@Suite struct LeadingSpaceTests {
    @Test(arguments: [
        "(", "[", "{", "„",  // open punctuation (Ps)
        "“", "‘", "«", "‹",  // initial quotes (Pi)
        "\"", "'", "/", "¿", "¡", "@",
    ] as [Character])
    func noSpaceAfterAnOpener(previous: Character) {
        #expect(!LeadingSpace.needed(before: "Hello", previous: previous))
    }

    @Test(arguments: [" ", "\n", "\t"] as [Character])
    func noSpaceAfterWhitespace(previous: Character) {
        #expect(!LeadingSpace.needed(before: "Hello", previous: previous))
    }

    @Test func noSpaceWhenNothingIsBeforeTheCursor() {
        #expect(!LeadingSpace.needed(before: "Hello", previous: nil))
    }

    @Test(arguments: [
        ",", ".", ";", ":", "!", "?",
        ")", "]", "}",  // close punctuation (Pe)
        "”", "’", "»", "›",  // final quotes (Pf)
    ])
    func noSpaceBeforeClosingPunctuation(first: String) {
        #expect(!LeadingSpace.needed(before: first + " later", previous: "a"))
    }

    @Test(arguments: ["", " Hello", "\nHello"])
    func noSpaceBeforeEmptyOrSpacedText(text: String) {
        #expect(!LeadingSpace.needed(before: text, previous: "a"))
    }

    @Test(arguments: ["a", ".", ")", "”", "’", "#", "1"] as [Character])
    func spaceAfterAWordOrClosingMark(previous: Character) {
        #expect(LeadingSpace.needed(before: "Hello", previous: previous))
    }

    @Test(arguments: [
        ("\"", "t"),  // He said "ship it"
        ("\"", "."),  // He said "ship it."
        ("'", "s"),  // the students'
        ("'", "e"),  // It's 'done'
        ("\"", ")"),
    ] as [(Character, Character)])
    func spaceAfterAStraightQuoteThatCloses(previous: Character, beforePrevious: Character) {
        #expect(LeadingSpace.needed(before: "and left", previous: previous, beforePrevious: beforePrevious))
    }

    @Test(arguments: ["\"", "'"] as [Character], [nil, " ", "\n", "(", "\"", "\u{201C}"] as [Character?])
    func noSpaceAfterAStraightQuoteThatOpens(previous: Character, beforePrevious: Character?) {
        #expect(!LeadingSpace.needed(before: "Hello", previous: previous, beforePrevious: beforePrevious))
    }

    @Test(arguments: ["(", "[", "\u{201C}", "/", "@", "¿", " "] as [Character])
    func theCharacterBeforeMattersOnlyForAStraightQuote(previous: Character) {
        #expect(!LeadingSpace.needed(before: "Hello", previous: previous, beforePrevious: "a"))
    }

    @Test func readsTheCharacterBeforeOnlyForAStraightQuote() {
        var reads = 0
        func read() -> Character? {
            reads += 1
            return "a"
        }
        // Called outside #expect, which evaluates every argument to show it on failure.
        let afterWord = LeadingSpace.needed(before: "then", previous: "b", beforePrevious: read())
        #expect(afterWord)
        #expect(reads == 0)
        let afterQuote = LeadingSpace.needed(before: "then", previous: "\"", beforePrevious: read())
        #expect(afterQuote)
        #expect(reads == 1)
    }

    @Test func doesNotReadTheCursorWhenTheTextRulesOutASpace() {
        var reads = 0
        func read() -> Character? {
            reads += 1
            return "a"
        }
        // Called outside #expect, which evaluates every argument to show it on failure.
        let afterComma = LeadingSpace.needed(before: ", then", previous: read())
        #expect(!afterComma)
        #expect(reads == 0)
        let afterWord = LeadingSpace.needed(before: "then", previous: read())
        #expect(afterWord)
        #expect(reads == 1)
    }
}

@Suite struct PrecedingTextTests {
    @Test(arguments: [
        ("update", true), ("ship it.", true), ("He said \"ship it\"", true), ("the students'", true),
        ("", false), ("Hello ", false), ("Buy milk\n", false), ("see (", false), ("He said \"", false), ("\"", false),
    ])
    func decidesFromTheLastTwoCharacters(preceding: String, space: Bool) {
        #expect(LeadingSpace.needed(before: "I will", preceding: preceding) == space)
    }

    @Test func noSpaceWhenNothingIsKnown() {
        #expect(!LeadingSpace.needed(before: "I will", preceding: nil))
    }

    @Test func doesNotReadTheTextBeforeTheCursorWhenTheTextRulesOutASpace() {
        var reads = 0
        func read() -> String? {
            reads += 1
            return "a"
        }
        let afterComma = LeadingSpace.needed(before: ", then", preceding: read())
        #expect(!afterComma)
        #expect(reads == 0)
        let afterWord = LeadingSpace.needed(before: "then", preceding: read())
        #expect(afterWord)
        #expect(reads == 1)
    }
}

@Suite struct LastInsertionTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let slack = "com.tinyspeck.slackmacgap"

    private func record(_ text: String = "Thanks for the update", field: Int? = nil) -> LastInsertion {
        LastInsertion(text: text, app: slack, field: field, time: start)
    }

    @Test func keepsTheLastTwoCharacters() {
        #expect(record().ending == "te")
        #expect(record("a").ending == "a")
    }

    @Test func standsInForTheTextBeforeTheCursorInTheSameApp() {
        let preceding = record().preceding(app: slack, now: start + 30)
        #expect(preceding == "te")
        #expect(LeadingSpace.needed(before: "I will look at it", preceding: preceding))
    }

    @Test(arguments: [0, LastInsertion.lifetime])
    func standsInUpToItsLifetime(age: TimeInterval) {
        #expect(record().preceding(app: slack, now: start + age) == "te")
    }

    @Test(arguments: [LastInsertion.lifetime + 0.001, -0.001, 3600])
    func goesStaleAfterItsLifetimeOrIfTheClockGoesBack(age: TimeInterval) {
        #expect(record().preceding(app: slack, now: start + age) == nil)
    }

    @Test func standsInOnlyForTheSameApp() {
        #expect(record().preceding(app: "com.google.Chrome", now: start + 1) == nil)
    }

    @Test(arguments: [(7, 7, true), (7, 8, false), (nil, 8, true), (7, nil, true), (nil, nil, true)] as [(Int?, Int?, Bool)])
    func standsInForTheSameFieldWhenBothAreKnown(recorded: Int?, asked: Int?, matches: Bool) {
        #expect((record(field: recorded).preceding(app: slack, field: asked, now: start + 1) != nil) == matches)
    }

    @Test func aBreakAtTheEndOfTheLastInsertionNeedsNoSpace() {
        let preceding = record("Buy milk\n").preceding(app: slack, now: start + 1)
        #expect(preceding == "k\n")
        #expect(!LeadingSpace.needed(before: "Eggs", preceding: preceding))
    }
}
