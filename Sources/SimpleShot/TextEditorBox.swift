import AppKit

final class TextEditorTextView: NSTextView {
    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: // return / keypad enter
            if event.modifierFlags.contains(.shift) {
                super.keyDown(with: event)
            } else {
                onCommit?()
            }
            return
        case 53: // esc
            onCancel?()
            return
        default:
            super.keyDown(with: event)
        }
    }
}

/// Transparent, resizable text box. The four dots on the sides adjust the
/// width and height; the text wraps inside it.
final class TextEditorBox: NSView, NSTextViewDelegate {
    enum Edge {
        case left, right, top, bottom
    }

    static let textPadding = NSSize(width: 8, height: 6)

    let textView = TextEditorTextView(frame: .zero)
    private(set) var fontSize: CGFloat
    let fontName: String?

    var textColor: NSColor {
        didSet {
            textView.textColor = textColor
            textView.typingAttributes[.foregroundColor] = textColor
            needsDisplay = true
        }
    }

    private var resizingEdge: Edge?
    private var resizeStartFrame: CGRect = .zero
    private var resizeStartPoint: CGPoint = .zero

    init(textColor: NSColor, fontSize: CGFloat, fontName: String? = nil) {
        self.textColor = textColor
        self.fontSize = fontSize
        self.fontName = fontName
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 44))

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.textColor = textColor
        textView.font = textFont(ofSize: fontSize)
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.delegate = self
        addSubview(textView)

        updateTextViewFrame()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    var string: String { textView.string }

    private func textFont(ofSize size: CGFloat) -> NSFont {
        if let fontName, let font = NSFont(name: fontName, size: size) {
            return font
        }
        return .systemFont(ofSize: size, weight: .medium)
    }

    func setFontSize(_ size: CGFloat) {
        fontSize = min(64, max(9, size))
        textView.font = textFont(ofSize: fontSize)
        growHeightIfNeeded()
        needsDisplay = true
    }

    func growHeightIfNeeded() {
        let font = textFont(ofSize: fontSize)
        let text = textView.string.isEmpty ? "Text" : textView.string
        let width = max(1, bounds.width - Self.textPadding.width * 2)
        let bounding = (text as NSString).boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        let needed = max(44, ceil(bounding.height) + Self.textPadding.height * 2 + 2)
        if needed > frame.height {
            frame.size.height = needed
            updateTextViewFrame()
            needsDisplay = true
        }
    }

    private func updateTextViewFrame() {
        let frame = bounds.insetBy(
            dx: Self.textPadding.width,
            dy: Self.textPadding.height
        )
        textView.frame = frame
        textView.textContainer?.containerSize = NSSize(
            width: max(1, frame.width),
            height: max(1, frame.height)
        )
        textView.textContainer?.widthTracksTextView = true
    }

    // MARK: Handle geometry

    private var dotCenters: [(Edge, CGPoint)] {
        [
            (.left, CGPoint(x: bounds.minX, y: bounds.midY)),
            (.right, CGPoint(x: bounds.maxX, y: bounds.midY)),
            (.top, CGPoint(x: bounds.midX, y: bounds.minY)),
            (.bottom, CGPoint(x: bounds.midX, y: bounds.maxY))
        ]
    }

    private func dotHitRect(at center: CGPoint) -> CGRect {
        CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)
    }

    private func edge(at point: CGPoint) -> Edge? {
        for (edge, center) in dotCenters where dotHitRect(at: center).contains(point) {
            return edge
        }
        return nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if edge(at: point) != nil {
            return self
        }
        return super.hitTest(point)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for (edge, center) in dotCenters {
            let cursor: NSCursor
            switch edge {
            case .left, .right: cursor = .resizeLeftRight
            case .top, .bottom: cursor = .resizeUpDown
            }
            addCursorRect(dotHitRect(at: center), cursor: cursor)
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let edge = edge(at: point) {
            resizingEdge = edge
            resizeStartFrame = frame
            resizeStartPoint = point
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let edge = resizingEdge else {
            super.mouseDragged(with: event)
            return
        }

        let point = convert(event.locationInWindow, from: nil)
        let dx = point.x - resizeStartPoint.x
        let dy = point.y - resizeStartPoint.y
        let minimumWidth: CGFloat = 90
        let minimumHeight: CGFloat = 40

        var newFrame = resizeStartFrame
        switch edge {
        case .left:
            let newMinX = min(
                resizeStartFrame.minX + dx,
                resizeStartFrame.maxX - minimumWidth
            )
            newFrame.origin.x = newMinX
            newFrame.size.width = resizeStartFrame.maxX - newMinX
        case .right:
            newFrame.size.width = max(minimumWidth, resizeStartFrame.width + dx)
        case .top:
            let newMinY = min(
                resizeStartFrame.minY + dy,
                resizeStartFrame.maxY - minimumHeight
            )
            newFrame.origin.y = newMinY
            newFrame.size.height = resizeStartFrame.maxY - newMinY
        case .bottom:
            newFrame.size.height = max(minimumHeight, resizeStartFrame.height + dy)
        }

        frame = newFrame
        updateTextViewFrame()
        if edge == .left || edge == .right {
            growHeightIfNeeded()
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard resizingEdge != nil else {
            super.mouseUp(with: event)
            return
        }
        resizingEdge = nil
        window?.makeFirstResponder(textView)
    }

    // MARK: Drawing

    func textDidChange(_ notification: Notification) {
        growHeightIfNeeded()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let borderRect = bounds.insetBy(dx: 0.5, dy: 0.5)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = .zero
        shadow.set()
        NSColor.black.withAlphaComponent(0.55).setStroke()
        let contrast = NSBezierPath(rect: borderRect)
        contrast.lineWidth = 2
        contrast.stroke()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.82).setStroke()
        let dashed = NSBezierPath(rect: borderRect)
        dashed.lineWidth = 1
        dashed.setLineDash([5, 3], count: 2, phase: 0)
        dashed.stroke()

        if textView.string.isEmpty {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: textFont(ofSize: fontSize),
                .foregroundColor: NSColor.white.withAlphaComponent(0.4)
            ]
            "Text".draw(
                at: CGPoint(
                    x: Self.textPadding.width,
                    y: Self.textPadding.height
                ),
                withAttributes: attributes
            )
        }

        for (_, center) in dotCenters {
            let rect = CGRect(
                x: center.x - 3.5,
                y: center.y - 3.5,
                width: 7,
                height: 7
            )
            let dot = NSBezierPath(ovalIn: rect)
            NSColor.white.setFill()
            dot.fill()
            NSColor.controlAccentColor.setStroke()
            dot.lineWidth = 1.3
            dot.stroke()
        }
    }
}
