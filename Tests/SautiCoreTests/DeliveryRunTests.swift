import Testing
@testable import SautiCore

@MainActor
@Suite struct DeliveryRunTests {
    enum Outcome: Equatable {
        case inserted(String, secureInput: Bool)
        case held(HoldReason, keepInHistory: Bool)
        case dropped
    }

    /// What the reads see, changed by the user while the reads wait.
    final class Desk {
        var front = "com.apple.Notes"
        var secure = false
        var locked = false
        var spokenSecure = false
    }

    private func run(_ desk: Desk, duringReads: @escaping (Desk) -> Void = { _ in }) async -> Outcome {
        await DeliveryPolicy.run(
            prepare: {
                duringReads(desk)
                return "prepared"
            },
            facts: {
                DeliveryFacts(secureAtRelease: desk.spokenSecure, secureNow: desk.secure, screenLocked: desk.locked,
                              appAtRelease: "com.apple.Notes", appNow: desk.front)
            },
            insert: { .inserted($0, secureInput: $1) },
            hold: { .held($0, keepInHistory: $1) },
            drop: { .dropped })
    }

    @Test func nothingChangedDuringTheReadsPastesWhatTheReadsPrepared() async {
        #expect(await run(Desk()) == .inserted("prepared", secureInput: false))
    }

    @Test func anAppSwitchDuringTheReadsHoldsTheText() async {
        let outcome = await run(Desk()) { $0.front = "com.apple.Terminal" }
        #expect(outcome == .held(.appChanged, keepInHistory: true))
    }

    @Test func aLockDuringTheReadsHoldsTheText() async {
        #expect(await run(Desk()) { $0.locked = true } == .held(.screenLocked, keepInHistory: true))
    }

    @Test func aLockDuringTheReadsDropsASecret() async {
        let desk = Desk()
        desk.spokenSecure = true
        desk.secure = true
        #expect(await run(desk) { $0.locked = true } == .dropped)
    }

    @Test func aPasswordFieldFocusedDuringTheReadsGetsTheSecurePlan() async {
        #expect(await run(Desk()) { $0.secure = true } == .inserted("prepared", secureInput: true))
    }
}
