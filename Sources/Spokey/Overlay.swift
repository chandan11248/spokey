import AppKit

/// The small label near the bottom of the screen. It never takes clicks or the keyboard away from your app.
@MainActor
final class Overlay {
    /// How loud you are, from 0 to 1.
    var level: Float = 0 { didSet { dot.level = CGFloat(level) } }

    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let label = NSTextField(labelWithString: "")
    private let dot = LevelDot()
    private var hiding: Task<Void, Never>?

    init() {
        label.font = .systemFont(ofSize: 14, weight: .medium)
        let row = NSStackView(views: [dot, label])
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 9, left: 16, bottom: 9, right: 16)

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 18
        background.layer?.masksToBounds = true
        row.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: background.leadingAnchor), row.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            row.topAnchor.constraint(equalTo: background.topAnchor), row.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])

        panel.contentView = background
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
    }

    func show(_ text: String, withLevel: Bool = false) {
        hiding?.cancel()
        label.stringValue = text
        level = 0
        dot.isHidden = !withLevel
        guard let content = panel.contentView, let area = NSScreen.main?.visibleFrame else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.minY + 40, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }

    /// Shows a message for a few seconds.
    func flash(_ text: String) {
        show(text)
        hiding = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { hide() }
        }
    }

    func hide() {
        hiding?.cancel()
        panel.orderOut(nil)
    }
}

/// A red dot that grows with your voice, so you can see the microphone hears you.
private final class LevelDot: NSView {
    var level: CGFloat = 0 { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: 16, height: 16) }

    override func draw(_ dirtyRect: NSRect) {
        let size = 7 + 9 * min(1, max(0, level))
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: NSRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size)).fill()
    }
}
