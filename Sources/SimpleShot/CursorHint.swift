import AppKit

/// Small dark pill that follows the pointer while the overlay is waiting for
/// a selection. It is a plain view so moving it does not redraw the frozen
/// screen capture.
final class CursorHintView: NSView {
    private var hintText = ""
    private let font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    private let horizontalPadding: CGFloat = 14
    private let verticalPadding: CGFloat = 7
    private let shadowMargin: CGFloat = 4

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func setText(_ text: String) {
        guard text != hintText else { return }
        hintText = text

        let size = (text as NSString).size(withAttributes: attributes)
        frame.size = NSSize(
            width: ceil(size.width) + horizontalPadding * 2 + shadowMargin * 2,
            height: ceil(size.height) + verticalPadding * 2 + shadowMargin * 2
        )
        needsDisplay = true
    }

    private var attributes: [NSAttributedString.Key: Any] {
        [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(0.94)
        ]
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !hintText.isEmpty else { return }

        let pill = bounds.insetBy(dx: shadowMargin, dy: shadowMargin)
        let radius = pill.height / 2
        let path = NSBezierPath(roundedRect: pill, xRadius: radius, yRadius: radius)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 10
        shadow.shadowOffset = .zero
        shadow.set()
        NSColor.black.withAlphaComponent(0.8).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.14).setStroke()
        let border = NSBezierPath(roundedRect: pill, xRadius: radius, yRadius: radius)
        border.lineWidth = 0.5
        border.stroke()

        let attributes = attributes
        let size = (hintText as NSString).size(withAttributes: attributes)
        (hintText as NSString).draw(
            at: NSPoint(
                x: bounds.midX - size.width / 2,
                y: bounds.midY - size.height / 2
            ),
            withAttributes: attributes
        )
    }
}
