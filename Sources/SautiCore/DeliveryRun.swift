extension DeliveryPolicy {
    /// Runs one delivery: the reads that wait on other apps first, then the rules on facts read
    /// after them, then the paste or the hold. Neither `facts`, `insert` nor `hold` can wait, so
    /// an app switch, a lock or a password field during the reads is seen by the rules.
    public static func run<Prepared, Outcome>(
        isolation: isolated (any Actor)? = #isolation,
        prepare: () async -> Prepared,
        facts: () -> DeliveryFacts,
        insert: (Prepared, _ secureInput: Bool) -> Outcome,
        hold: (HoldReason, _ keepInHistory: Bool) -> Outcome,
        drop: () -> Outcome
    ) async -> Outcome {
        let prepared = await prepare()
        switch decide(facts()) {
        case .insert(let secureInput): return insert(prepared, secureInput)
        case .hold(let reason, let keepInHistory): return hold(reason, keepInHistory)
        case .drop: return drop()
        }
    }
}
