import AppKit
import SautiCore

/// A small pill near the bottom of the screen: level bars while listening, a short
/// message otherwise. It never takes focus or mouse clicks.
@MainActor
final class Overlay {
    /// A message shows over the other states and gives way to the latest of them when it ends.
    /// Level bars replace a message at once.
    enum State: Equatable { case hidden, listening(handsFree: Bool), processing, message(String), status(String) }

    private let panel: NSPanel
    private let view = OverlayView()
    private var plan = PillPlan<State>(base: .hidden)
    private var tickWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 150, height: 36),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = view
    }

    /// An `important` message, about a dictation's text, is not replaced before its minimum read
    /// time and shows again after a recording that cut it. A `tag` lets it be withdrawn.
    /// Returns false when the pill did not change at once: a routine message is then dropped.
    @discardableResult
    func show(_ state: State, important: Bool = false, tag: PillTag? = nil) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let change: PillPlan<State>.Display? = switch state {
        case .message(let text): plan.raise(text, at: now, important: important, tag: tag)
        case .listening: plan.setBase(state, interrupts: true, at: now)
        case .hidden, .processing, .status: plan.setBase(state, interrupts: false, at: now)
        }
        display(change)
        scheduleTick()
        return change != nil
    }

    func withdraw(_ tag: PillTag) {
        display(plan.withdraw(tag, at: ProcessInfo.processInfo.systemUptime))
        scheduleTick()
    }

    func level(_ value: Float) {
        view.push(level: value)
    }

    private func display(_ change: PillPlan<State>.Display?) {
        guard let change else { return }
        let state: State = switch change {
        case .base(let base): base
        case .message(let text): .message(text)
        }
        view.state = state
        guard state != .hidden else { panel.orderOut(nil); return }
        position(text: state.text)
        panel.orderFrontRegardless()
        if case .message(let text) = change { announce(text) }
    }

    /// VoiceOver does not read the pill's panel by itself.
    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
    }

    private func scheduleTick() {
        tickWork?.cancel()
        guard let deadline = plan.nextDeadline else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.display(self.plan.tick(at: ProcessInfo.processInfo.systemUptime))
            self.scheduleTick()
        }
        tickWork = work
        let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func position(text: String?) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let width = text.map { CGFloat(NoticeLayout.width(text: OverlayView.width(of: $0), screen: frame.width)) } ?? 150
        panel.setFrame(NSRect(x: frame.midX - width / 2, y: frame.minY + 48, width: width, height: 36), display: true)
    }
}

private extension Overlay.State {
    var text: String? {
        switch self {
        case .message(let text), .status(let text): text
        default: nil
        }
    }
}

private final class OverlayView: NSView {
    var state: Overlay.State = .hidden { didSet { if case .listening = state {} else { levels = Array(repeating: 0, count: 14) }; needsDisplay = true } }
    private var levels = Array(repeating: Float(0), count: 14)

    func push(level: Float) {
        levels.removeFirst()
        levels.append(level)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 17, yRadius: 17)
        NSColor(white: 0.08, alpha: 0.88).setFill()
        pill.fill()
        switch state {
        case .listening(let handsFree):
            drawBars(color: handsFree ? .systemOrange : .white)
        case .processing:
            drawBars(color: NSColor(white: 1, alpha: 0.35))
        case .message(let text), .status(let text):
            drawText(text)
        case .hidden:
            break
        }
    }

    private func drawBars(color: NSColor) {
        color.setFill()
        let barWidth: CGFloat = 4, gap: CGFloat = 4
        let total = CGFloat(levels.count) * (barWidth + gap) - gap
        var x = bounds.midX - total / 2
        for level in levels {
            let height = max(4, CGFloat(level) * (bounds.height - 14))
            NSBezierPath(roundedRect: NSRect(x: x, y: bounds.midY - height / 2, width: barWidth, height: height), xRadius: 2, yRadius: 2).fill()
            x += barWidth + gap
        }
    }

    private static let textAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingMiddle
        return [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: paragraph]
    }()

    static func width(of text: String) -> Double {
        (text as NSString).size(withAttributes: textAttributes).width
    }

    private func drawText(_ text: String) {
        let height = (text as NSString).size(withAttributes: Self.textAttributes).height
        let inset = NoticeLayout.padding / 2
        let line = NSRect(x: bounds.minX + inset, y: bounds.midY - height / 2, width: bounds.width - 2 * inset, height: height)
        (text as NSString).draw(in: line, withAttributes: Self.textAttributes)
    }
}
