/// Marks a message that is withdrawn when what it describes changes.
public enum PillTag: Sendable {
    /// About the dictation held for Ctrl+Cmd+V.
    case held
    /// About text left on the clipboard until it is restored.
    case copied
}

/// What the overlay pill shows: one message at a time over a base state (level bars, progress, a
/// status or nothing). Times are seconds on one clock, such as the system uptime.
public struct PillPlan<Base: Equatable>: Equatable {
    public enum Display: Equatable {
        case base(Base)
        case message(String)
    }

    private struct Notice: Equatable {
        let text: String
        let important: Bool
        let tag: PillTag?
    }

    private struct Shown: Equatable {
        let notice: Notice
        let since: Double
        var readUntil: Double { since + NoticeLayout.minimumRead(for: notice.text) }
        var hideAt: Double { since + NoticeLayout.duration(for: notice.text) }
    }

    public private(set) var base: Base
    private var interrupted = false
    private var shown: Shown?
    /// Important messages waiting their turn, in order.
    private var queue: [Notice] = []

    public init(base: Base) {
        self.base = base
    }

    /// When `tick` has something to do next.
    public var nextDeadline: Double? {
        guard let shown else { return nil }
        return queue.isEmpty ? shown.hideAt : shown.readUntil
    }

    /// A base that `interrupts`, such as the listening bars, replaces any message at once; an
    /// important one cut before its minimum read time shows first once they end. Any other base
    /// waits under the message on screen.
    public mutating func setBase(_ base: Base, interrupts: Bool, at now: Double) -> Display? {
        self.base = base
        if interrupts {
            if let cut = shown, cut.notice.important, now < cut.readUntil {
                queue = [cut.notice] + queue.filter { $0.text != cut.notice.text }
            }
            shown = nil
            interrupted = true
            return .base(base)
        }
        interrupted = false
        guard shown == nil else { return nil }
        return showNext(at: now) ?? .base(base)
    }

    /// The newest message shows at once, unless the bars are up or an important message has not
    /// had its minimum read time: then an important one waits its turn and a routine one is dropped.
    public mutating func raise(_ message: String, at now: Double, important: Bool = false, tag: PillTag? = nil)
        -> Display?
    {
        let notice = Notice(text: message, important: important, tag: tag)
        let busy = interrupted || shown.map { $0.notice.important && now < $0.readUntil } == true
        guard busy else { return show(notice, at: now) }
        let pending = queue.map(\.text) + [shown?.notice.text].compactMap { $0 }
        if important, !pending.contains(message) { queue = queue + [notice] }
        return nil
    }

    /// Drops the messages with `tag`, waiting or on screen.
    public mutating func withdraw(_ tag: PillTag, at now: Double) -> Display? {
        queue = queue.filter { $0.tag != tag }
        guard shown?.notice.tag == tag else { return nil }
        shown = nil
        return showNext(at: now) ?? .base(base)
    }

    public mutating func tick(at now: Double) -> Display? {
        guard let shown else { return nil }
        if now >= shown.readUntil, let next = showNext(at: now) { return next }
        guard now >= shown.hideAt else { return nil }
        self.shown = nil
        return .base(base)
    }

    private mutating func showNext(at now: Double) -> Display? {
        guard let next = queue.first else { return nil }
        queue = Array(queue.dropFirst())
        return show(next, at: now)
    }

    private mutating func show(_ notice: Notice, at now: Double) -> Display {
        shown = Shown(notice: notice, since: now)
        return .message(notice.text)
    }
}
