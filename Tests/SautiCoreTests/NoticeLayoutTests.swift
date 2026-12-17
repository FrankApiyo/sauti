import Testing
@testable import SautiCore

@Suite struct NoticeLayoutTests {
    @Test(arguments: [100.0, 480, 631, 630.4])
    func thePillFitsItsTextOnAWideScreen(textWidth: Double) {
        let width = NoticeLayout.width(text: textWidth, screen: 1440)
        #expect(width >= textWidth + NoticeLayout.padding)
        #expect(width == width.rounded())
    }

    @Test func thePillStaysInsideANarrowScreen() {
        let width = NoticeLayout.width(text: 900, screen: 800)
        #expect(width == 800 - 2 * NoticeLayout.screenMargin)
    }

    @Test(arguments: [(0, 1.5), (10, 2.1), (81, 6.36), (105, 7.8), (108, 7.98), (109, 8), (500, 8)])
    func aMessageStaysLongerTheLongerItIs(characters: Int, seconds: Double) {
        let duration = NoticeLayout.duration(for: String(repeating: "a", count: characters))
        #expect(abs(duration - seconds) < 0.0001)
    }
}
