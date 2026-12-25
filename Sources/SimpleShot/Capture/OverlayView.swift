import AppKit
import SimpleShotKit
import Combine
import SwiftUI

// MARK: - Result

enum OverlayResult {
    case screenshot(NSImage)
    case savedImage(URL)
    case copiedText(TextRecognitionResult)
    case video(rect: CGRect, screen: NSScreen, scale: CGFloat)
    case gif(rect: CGRect, screen: NSScreen, scale: CGFloat)
    case scroll(rect: CGRect, screen: NSScreen, scale: CGFloat)
    case cancel
}

struct HoverWindowInfo: Identifiable {
    let id: CGWindowID
    let owner: String
    let name: String
    let frame: CGRect
}

enum OCRStatus {
    case reading
    case noText
    case failed
}

@MainActor
final class OCRStatusModel: ObservableObject {
    @Published var status: OCRStatus = .reading
    var onCancel: (() -> Void)?
}

private struct OCRStatusView: View {
    @ObservedObject var model: OCRStatusModel

    private var message: String {
        switch model.status {
        case .reading: return "Reading text…"
        case .noText: return "No text found · drag a new area"
        case .failed: return "Couldn’t read text · drag to try again"
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            if model.status == .reading {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.orange)
            }

            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 14)

            Button {
                model.onCancel?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 20, height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.1))
                    )
            }
            .buttonStyle(.plain)
            .help("Cancel (Esc)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.82))
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Window

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - Overlay view

final class OverlayView: NSView {
    private enum Handle: CaseIterable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

        var point: CGPoint {
            switch self {
            case .topLeft: return CGPoint(x: 0, y: 0)
            case .top: return CGPoint(x: 0.5, y: 0)
            case .topRight: return CGPoint(x: 1, y: 0)
            case .right: return CGPoint(x: 1, y: 0.5)
            case .bottomRight: return CGPoint(x: 1, y: 1)
            case .bottom: return CGPoint(x: 0.5, y: 1)
            case .bottomLeft: return CGPoint(x: 0, y: 1)
            case .left: return CGPoint(x: 0, y: 0.5)
            }
        }
    }

    private enum ArrowHandle {
        case start
        case center
        case end
    }

    private enum Interaction {
        case idle
        case drafting(start: CGPoint)
        case moving(start: CGPoint, original: CGRect)
        case resizing(handle: Handle, original: CGRect, start: CGPoint)
        case drawing
        case pressingWindow(start: CGPoint, window: HoverWindowInfo)
        case pressingOCR(start: CGPoint)
        case movingAnnotation(id: UUID, start: CGPoint, original: Annotation)
        case resizingAnnotationEnd(id: UUID, handle: ArrowHandle, original: Annotation)
        case bendingArrow(id: UUID, original: Annotation)

        var showsHandles: Bool {
            switch self {
            case .idle, .drafting, .moving, .resizing, .drawing, .pressingOCR,
                 .movingAnnotation, .resizingAnnotationEnd, .bendingArrow:
                return true
            case .pressingWindow:
                return false
            }
        }

        var showsMagnifier: Bool {
            switch self {
            case .drafting, .resizing: return true
            default: return false
            }
        }
    }

    let mode: OverlayMode
    private let captured: CGImage
    private let scale: CGFloat
    private let screen: NSScreen

    var onResult: ((OverlayResult) -> Void)?

    private(set) var selection: CGRect? {
        didSet {
            guard mode == .ocr, oldValue != selection, !hasFinished else { return }
            // Any selection change makes an in-flight OCR read stale, and the
            // status pill should stay near the selection while dragging/nudging.
            ocrGeneration += 1
            cancelOCRRead()
            positionOCRStatus()
        }
    }
    private var annotations: [Annotation] = []
    private var draftAnnotation: Annotation?
    private var interaction: Interaction = .idle
    private var hasFinished = false
    private var trackingArea: NSTrackingArea?

    private let toolbarModel: CaptureToolbarModel
    private var toolbarHost: NSHostingView<CaptureToolbarView>?
    private var cursorHint: CursorHintView?
    private var cancellables = Set<AnyCancellable>()

    private let hoverWindows: [HoverWindowInfo]
    private var hoveredWindow: HoverWindowInfo?
    private var lastMousePoint: CGPoint?

    private var textEditor: TextEditorBox?
    private var textEditOriginal: Annotation?
    private var textEditOriginalIndex: Int?
    private var isEditingText = false
    private var ocrGeneration = 0
    private var ocrJob: TextRecognitionJob?
    private var ocrPendingRead: DispatchWorkItem?
    private var ocrStatusModel: OCRStatusModel?
    private var ocrHudHost: NSHostingView<OCRStatusView>?

    private var selectedAnnotationID: UUID? {
        didSet { syncSelectedText() }
    }

    private let gap: CGFloat = 10
    private let margin: CGFloat = 10

    init(captured: CapturedScreen, mode: OverlayMode) {
        self.captured = captured.image
        self.scale = captured.scale
        self.screen = captured.screen
        self.mode = mode
        let toolbarMode: ToolbarMode
        switch mode {
        case .video: toolbarMode = .video
        case .gif: toolbarMode = .gif
        case .scroll: toolbarMode = .scroll
        default: toolbarMode = .screenshot
        }
        self.toolbarModel = CaptureToolbarModel(mode: toolbarMode)

        let viewBounds = NSRect(origin: .zero, size: captured.screen.frame.size)
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let screenTopInCG = mainHeight - captured.screen.frame.maxY
        self.hoverWindows = captured.windows.compactMap { info in
            var frame = info.frame
            frame.origin.x -= captured.screen.frame.minX
            frame.origin.y -= screenTopInCG
            let clipped = frame.intersection(viewBounds)
            guard clipped.width >= 40, clipped.height >= 30 else { return nil }
            return HoverWindowInfo(
                id: info.id,
                owner: info.owner,
                name: info.name,
                frame: clipped
            )
        }

        super.init(frame: viewBounds)
        toolbarModel.sketchEnabled = MainActor.assumeIsolated {
            SettingsStore.shared.sketchEnabled
        }
        toolbarModel.onAction = { [weak self] action in
            self?.handleToolbarAction(action)
        }
        toolbarModel.onLayoutChange = { [weak self] in
            DispatchQueue.main.async {
                self?.refreshToolbarLayout()
            }
        }

        toolbarModel.$tool
            .dropFirst()
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if self.isEditingText, self.toolbarModel.tool != .text {
                        self.commitTextEditor()
                    }
                    if self.toolbarModel.tool != .select, self.selectedAnnotationID != nil {
                        self.selectedAnnotationID = nil
                        self.needsDisplay = true
                    }
                    guard let host = self.toolbarHost else { return }
                    host.layoutSubtreeIfNeeded()
                    self.positionToolbar()
                    self.needsDisplay = true
                }
            }
            .store(in: &cancellables)

        toolbarModel.$colorIndex
            .dropFirst()
            .sink { [weak self] index in
                guard let self else { return }
                let colors = Palette.menuColors
                let color = colors[min(max(index, 0), colors.count - 1)].color
                if let box = self.textEditor {
                    box.textColor = color
                    self.window?.makeFirstResponder(box.textView)
                } else {
                    self.applyColorToSelection(color)
                }
            }
            .store(in: &cancellables)

        toolbarModel.$textFontSize
            .dropFirst()
            .sink { [weak self] size in
                guard let self else { return }
                if let box = self.textEditor {
                    box.setFontSize(size)
                    self.window?.makeFirstResponder(box.textView)
                } else {
                    self.applyTextSizeToSelection(size)
                }
            }
            .store(in: &cancellables)

        toolbarModel.$sketchEnabled
            .dropFirst()
            .sink { enabled in
                MainActor.assumeIsolated {
                    SettingsStore.shared.sketchEnabled = enabled
                }
            }
            .store(in: &cancellables)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard NSGraphicsContext.current != nil else { return }

        let background = NSImage(cgImage: captured, size: bounds.size)
        background.draw(in: bounds)

        let highlight = selection ?? hoveredWindow?.frame
        let dim = NSBezierPath(rect: bounds)
        if let highlight, highlight.width > 0, highlight.height > 0 {
            dim.append(NSBezierPath(rect: highlight))
            dim.windingRule = .evenOdd
        }
        NSColor.black.withAlphaComponent(highlight == nil ? 0.3 : 0.48).setFill()
        dim.fill()

        if let selection {
            drawAnnotations(in: selection)
            drawSelectionChrome(selection)
            drawSizeBadge(for: selection)
            if let id = selectedAnnotationID,
               let annotation = annotations.first(where: { $0.id == id }) {
                drawAnnotationSelection(annotation, in: selection)
                if isArrowLike(annotation) {
                    drawArrowHandles(annotation, in: selection)
                }
            }
        } else if let hoveredWindow {
            drawWindowChrome(hoveredWindow)
        }

        if interaction.showsMagnifier, let lastMousePoint {
            drawMagnifier(at: lastMousePoint)
        }
    }

    private func drawAnnotations(in selection: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: selection).addClip()

        let redactionContext = RedactionRenderContext(
            captured: captured,
            scale: scale,
            selection: selection
        )
        context.saveGState()
        context.translateBy(x: selection.minX, y: selection.minY)
        for annotation in annotations {
            AnnotationRenderer.draw(annotation, redactionContext: redactionContext)
        }
        if let draftAnnotation {
            AnnotationRenderer.draw(draftAnnotation)
        }
        context.restoreGState()

        NSGraphicsContext.restoreGraphicsState()
    }

    private var overlayAccent: NSColor {
        switch mode {
        case .video, .gif: return .systemRed
        case .scroll: return .systemBlue
        default: return .controlAccentColor
        }
    }

    private func drawSelectionChrome(_ rect: CGRect) {
        let accent = overlayAccent

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = .zero
        shadow.set()

        accent.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 1.5
        border.stroke()
        NSGraphicsContext.restoreGraphicsState()

        guard interaction.showsHandles, selection != nil else { return }

        for handle in Handle.allCases {
            let unit = handle.point
            let isCorner = unit.x != 0.5 && unit.y != 0.5
            let side: CGFloat = isCorner ? 7 : 5
            let center = point(for: handle, in: rect)
            let handleRect = CGRect(
                x: center.x - side / 2,
                y: center.y - side / 2,
                width: side,
                height: side
            )
            let path = NSBezierPath(roundedRect: handleRect, xRadius: 2, yRadius: 2)
            NSColor.white.setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = 1.2
            path.stroke()
        }
    }

    private func drawWindowChrome(_ window: HoverWindowInfo) {
        let accent = overlayAccent

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 10
        shadow.shadowOffset = .zero
        shadow.set()

        accent.setStroke()
        let border = NSBezierPath(rect: window.frame.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 2
        border.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawSizeBadge(for rect: CGRect) {
        let width = Int((rect.width * scale).rounded())
        let height = Int((rect.height * scale).rounded())
        let text = "\(width) × \(height)"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        let size = text.size(withAttributes: attributes)
        var y = rect.minY - 24
        if y < margin {
            y = rect.maxY + 6
        }
        let badge = CGRect(
            x: rect.minX,
            y: y,
            width: size.width + 14,
            height: 18
        )
        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: badge, xRadius: 5, yRadius: 5).fill()
        text.draw(
            at: CGPoint(x: badge.minX + 7, y: badge.minY + 3),
            withAttributes: attributes
        )
    }

    // MARK: Magnifier

    private func drawMagnifier(at point: CGPoint) {
        let outerSize: CGFloat = 128
        let padding: CGFloat = 5
        let offset: CGFloat = 18
        let zoom: CGFloat = 8

        var x = point.x + offset
        var y = point.y + offset
        if x + outerSize > bounds.width - 8 {
            x = point.x - offset - outerSize
        }
        if y + outerSize + 24 > bounds.height - 8 {
            y = point.y - offset - outerSize
        }
        x = min(max(x, 8), bounds.width - outerSize - 8)
        y = min(max(y, 8), bounds.height - outerSize - 8)

        let outer = CGRect(x: x, y: y, width: outerSize, height: outerSize)
        let content = outer.insetBy(dx: padding, dy: padding)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 12
        shadow.shadowOffset = .zero
        shadow.set()
        NSColor.black.withAlphaComponent(0.88).setFill()
        NSBezierPath(roundedRect: outer, xRadius: 14, yRadius: 14).fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: content, xRadius: 10, yRadius: 10).addClip()

        let sourcePointSize = content.width / zoom
        let sourcePixelSize = sourcePointSize * scale
        let cursorPixel = CGPoint(x: point.x * scale, y: point.y * scale)
        let sourceRect = CGRect(
            x: cursorPixel.x - sourcePixelSize / 2,
            y: cursorPixel.y - sourcePixelSize / 2,
            width: sourcePixelSize,
            height: sourcePixelSize
        )
        let imageBounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(captured.width),
            height: CGFloat(captured.height)
        )
        let valid = sourceRect.intersection(imageBounds)

        if !valid.isEmpty, let crop = captured.cropping(to: valid) {
            let destination = CGRect(
                x: content.minX + (valid.minX - sourceRect.minX) / sourceRect.width * content.width,
                y: content.minY + (valid.minY - sourceRect.minY) / sourceRect.height * content.height,
                width: valid.width / sourceRect.width * content.width,
                height: valid.height / sourceRect.height * content.height
            )
            NSGraphicsContext.current?.imageInterpolation = .none
            let zoomed = NSImage(
                cgImage: crop,
                size: NSSize(width: valid.width, height: valid.height)
            )
            zoomed.draw(in: destination)
        }

        if sourcePixelSize >= 8 {
            let step = content.width / sourcePixelSize
            NSColor.white.withAlphaComponent(0.08).setStroke()
            var gridX = content.minX
            while gridX <= content.maxX {
                let line = NSBezierPath()
                line.move(to: CGPoint(x: gridX, y: content.minY))
                line.line(to: CGPoint(x: gridX, y: content.maxY))
                line.lineWidth = 0.5
                line.stroke()
                gridX += step
            }
            var gridY = content.minY
            while gridY <= content.maxY {
                let line = NSBezierPath()
                line.move(to: CGPoint(x: content.minX, y: gridY))
                line.line(to: CGPoint(x: content.maxX, y: gridY))
                line.lineWidth = 0.5
                line.stroke()
                gridY += step
            }
        }

        let center = CGPoint(x: content.midX, y: content.midY)
        NSColor.white.withAlphaComponent(0.9).setStroke()
        let cross = NSBezierPath()
        cross.move(to: CGPoint(x: center.x - 8, y: center.y))
        cross.line(to: CGPoint(x: center.x - 2, y: center.y))
        cross.move(to: CGPoint(x: center.x + 2, y: center.y))
        cross.line(to: CGPoint(x: center.x + 8, y: center.y))
        cross.move(to: CGPoint(x: center.x, y: center.y - 8))
        cross.line(to: CGPoint(x: center.x, y: center.y - 2))
        cross.move(to: CGPoint(x: center.x, y: center.y + 2))
        cross.line(to: CGPoint(x: center.x, y: center.y + 8))
        cross.lineWidth = 1
        cross.stroke()

        NSColor.controlAccentColor.setFill()
        NSBezierPath(
            ovalIn: CGRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3)
        ).fill()

        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.25).setStroke()
        let border = NSBezierPath(roundedRect: outer, xRadius: 14, yRadius: 14)
        border.lineWidth = 1
        border.stroke()

        let label = "\(Int(point.x * scale)), \(Int(point.y * scale))  ·  \(Int(zoom))×"
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.9)
        ]
        let labelSize = label.size(withAttributes: labelAttributes)
        var labelRect = CGRect(
            x: outer.midX - (labelSize.width + 16) / 2,
            y: outer.maxY + 5,
            width: labelSize.width + 16,
            height: 18
        )
        if labelRect.maxY > bounds.height - 4 {
            labelRect.origin.y = outer.minY - 23
        }
        NSColor.black.withAlphaComponent(0.74).setFill()
        NSBezierPath(roundedRect: labelRect, xRadius: 5, yRadius: 5).fill()
        label.draw(
            at: CGPoint(x: labelRect.minX + 8, y: labelRect.minY + 3),
            withAttributes: labelAttributes
        )
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        positionToolbar()
        positionOCRStatus()
    }

    private func showToolbarIfNeeded() {
        guard selection != nil, toolbarHost == nil else { return }
        // OCR mode uses its own compact status HUD, never the annotation toolbar.
        guard mode != .ocr else { return }

        let host = NSHostingView(rootView: CaptureToolbarView(model: toolbarModel))
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        addSubview(host)
        toolbarHost = host

        host.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            host.animator().alphaValue = 1
        }

        host.layoutSubtreeIfNeeded()
        positionToolbar()
    }

    private func removeToolbar() {
        toolbarHost?.removeFromSuperview()
        toolbarHost = nil
    }

    private func showOCRStatus() {
        if ocrHudHost == nil {
            let model = OCRStatusModel()
            model.onCancel = { [weak self] in
                self?.finish(.cancel)
            }
            let host = NSHostingView(rootView: OCRStatusView(model: model))
            host.wantsLayer = true
            host.layer?.backgroundColor = .clear
            addSubview(host)
            ocrStatusModel = model
            ocrHudHost = host
            host.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.08
                host.animator().alphaValue = 1
            }
        }
        ocrStatusModel?.status = .reading
        refreshOCRStatusLayout()
    }

    private func refreshOCRStatusLayout() {
        guard let host = ocrHudHost else { return }
        host.invalidateIntrinsicContentSize()
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
        positionOCRStatus()
        DispatchQueue.main.async { [weak self] in
            guard let self, let host = self.ocrHudHost else { return }
            host.invalidateIntrinsicContentSize()
            host.layoutSubtreeIfNeeded()
            self.positionOCRStatus()
        }
    }

    private func removeOCRStatus() {
        ocrGeneration += 1
        cancelOCRRead()
        ocrHudHost?.removeFromSuperview()
        ocrHudHost = nil
        ocrStatusModel = nil
    }

    private func positionOCRStatus() {
        guard let host = ocrHudHost, let selection else { return }
        host.layoutSubtreeIfNeeded()
        var size = host.fittingSize
        if size.width < 10 || size.height < 10 {
            size = host.intrinsicContentSize
        }
        guard size.width > 0, size.height > 0 else { return }

        var x = selection.midX - size.width / 2
        x = min(max(x, margin), bounds.width - size.width - margin)

        var y = selection.maxY + gap
        if y + size.height > bounds.height - margin {
            y = selection.minY - size.height - gap
        }
        if y < margin {
            y = min(bounds.height - size.height - margin, selection.maxY + gap)
        }
        if y < margin {
            y = margin
        }
        host.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    private func positionToolbar() {
        guard let host = toolbarHost, let selection else { return }

        host.layoutSubtreeIfNeeded()
        var size = host.fittingSize
        if size.width < 10 || size.height < 10 {
            size = host.intrinsicContentSize
        }
        guard size.width > 0, size.height > 0 else { return }

        var x = selection.midX - size.width / 2
        x = min(max(x, margin), bounds.width - size.width - margin)

        var y = selection.maxY + gap
        if y + size.height > bounds.height - margin {
            y = selection.minY - size.height - gap
        }
        if y < margin {
            y = min(bounds.height - size.height - margin, selection.maxY + gap)
        }
        if y < margin {
            y = margin
        }

        host.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
        debugLog(
            "toolbar tool=\(toolbarModel.tool.rawValue) interaction=\(String(describing: interaction)) selection=\(String(describing: selection)) host=\(host.frame) fitting=\(size)"
        )
    }

    private func refreshToolbarLayout() {
        guard let host = toolbarHost else { return }
        host.invalidateIntrinsicContentSize()
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
        positionToolbar()

        DispatchQueue.main.async { [weak self] in
            guard let self, let host = self.toolbarHost else { return }
            host.invalidateIntrinsicContentSize()
            host.layoutSubtreeIfNeeded()
            self.positionToolbar()
        }
    }

    /// Shows or hides the font-size control for a selected text annotation.
    private func syncSelectedText() {
        guard let id = selectedAnnotationID,
              let annotation = annotations.first(where: { $0.id == id }),
              annotation.tool == .text else {
            if toolbarModel.selectedTextSize != nil {
                toolbarModel.selectedTextSize = nil
                toolbarModel.onLayoutChange?()
            }
            return
        }

        if let index = paletteIndex(for: annotation.color) {
            toolbarModel.colorIndex = index
        }

        guard toolbarModel.selectedTextSize != annotation.fontSize else { return }
        toolbarModel.selectedTextSize = annotation.fontSize
        toolbarModel.textFontSize = annotation.fontSize
        toolbarModel.onLayoutChange?()
    }

    private func paletteIndex(for color: NSColor) -> Int? {
        guard let target = color.usingColorSpace(.sRGB) else { return nil }
        return Palette.menuColors.firstIndex { item in
            guard let candidate = item.color.usingColorSpace(.sRGB) else { return false }
            return abs(candidate.redComponent - target.redComponent) < 0.01
                && abs(candidate.greenComponent - target.greenComponent) < 0.01
                && abs(candidate.blueComponent - target.blueComponent) < 0.01
        }
    }

    private func applyColorToSelection(_ color: NSColor) {
        guard let id = selectedAnnotationID,
              let index = annotations.firstIndex(where: { $0.id == id }),
              annotations[index].tool == .text else { return }

        var annotation = annotations[index]
        guard !annotation.color.isEqual(color) else { return }

        annotation.color = color
        let rect = annotation.textRect.width > 1
            ? annotation.textRect
            : CGRect(
                origin: annotation.points.first ?? .zero,
                size: CGSize(width: 220, height: 44)
            )
        annotation.textImage = TextImageRenderer.makeImage(
            text: annotation.text ?? "",
            fontSize: annotation.fontSize,
            color: color,
            size: rect.size,
            padding: TextEditorBox.textPadding,
            fontName: annotation.fontName
        )
        annotations[index] = annotation
        needsDisplay = true
    }

    /// Re-renders the selected text annotation at a new font size.
    private func applyTextSizeToSelection(_ size: CGFloat) {
        guard let id = selectedAnnotationID,
              let index = annotations.firstIndex(where: { $0.id == id }),
              annotations[index].tool == .text else { return }

        var annotation = annotations[index]
        guard abs(annotation.fontSize - size) > 0.01 else { return }

        annotation.fontSize = size
        let padding = TextEditorBox.textPadding
        var rect = annotation.textRect.width > 1
            ? annotation.textRect
            : CGRect(
                origin: annotation.points.first ?? .zero,
                size: CGSize(width: 220, height: 44)
            )

        let font = annotation.fontName.flatMap { NSFont(name: $0, size: size) }
            ?? NSFont.systemFont(ofSize: size, weight: .medium)
        let text = annotation.text ?? ""
        let bounding = (text as NSString).boundingRect(
            with: NSSize(
                width: max(1, rect.width - padding.width * 2),
                height: .greatestFiniteMagnitude
            ),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        rect.size.height = max(
            rect.height,
            ceil(bounding.height) + padding.height * 2 + 2
        )
        annotation.textRect = rect

        annotation.textImage = TextImageRenderer.makeImage(
            text: text,
            fontSize: size,
            color: annotation.color,
            size: rect.size,
            padding: padding,
            fontName: annotation.fontName
        )

        annotations[index] = annotation
        toolbarModel.selectedTextSize = size
        needsDisplay = true
    }

    private func debugLog(_ message: @autoclosure () -> String) {
        guard ProcessInfo.processInfo.environment["SIMPLESHOT_DEBUG"] == "1" else { return }
        guard let data = (message() + "\n").data(using: .utf8) else { return }
        FileHandle.standardError.write(data)
    }

    private func updateSizeModel() {
        if let selection {
            toolbarModel.selectionSize = CGSize(
                width: selection.width * scale,
                height: selection.height * scale
            )
        } else {
            toolbarModel.selectionSize = .zero
        }
        toolbarModel.canUndo = !annotations.isEmpty
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        debugLog(
            "mouseDown \(point) tool=\(toolbarModel.tool.rawValue) interaction=\(String(describing: interaction)) selection=\(String(describing: selection)) inToolbar=\(isInsideToolbar(point))"
        )

        if isInsideToolbar(point) { return }

        if isEditingText {
            commitTextEditor()
            return
        }

        window?.makeFirstResponder(self)
        lastMousePoint = point
        cursorHint?.isHidden = true

        guard let selection else {
            if hoveredWindow == nil {
                hoveredWindow = windowUnder(point)
            }
            if let hoveredWindow {
                interaction = .pressingWindow(start: point, window: hoveredWindow)
            } else {
                beginDraft(at: point)
            }
            return
        }

        if toolbarModel.tool == .select,
           let (handle, annotation) = arrowHandle(at: point, in: selection) {
            selectedAnnotationID = annotation.id
            if handle == .center {
                interaction = .bendingArrow(
                    id: annotation.id,
                    original: annotation
                )
            } else {
                interaction = .resizingAnnotationEnd(
                    id: annotation.id,
                    handle: handle,
                    original: annotation
                )
            }
            return
        }

        if let handle = handle(at: point, in: selection) {
            if mode == .ocr {
                ocrGeneration += 1
            }
            interaction = .resizing(handle: handle, original: selection, start: point)
            return
        }

        let hitAnnotation = toolbarModel.tool == .select
            ? annotation(at: point, in: selection)
            : nil

        if event.clickCount == 2, toolbarModel.tool == .select {
            if let hitAnnotation, hitAnnotation.tool == .text {
                beginEditingExistingText(hitAnnotation, in: selection)
                return
            }
            if let hitAnnotation {
                // Keep the shape selected instead of copying and closing on
                // an accidental double click.
                selectedAnnotationID = hitAnnotation.id
                return
            }
            // Double-clicking empty space no longer copies and closes the
            // overlay; that was too easy to trigger while finishing text.
            // Use Return, ⌘C, or the Copy button to confirm deliberately.
        }

        if let hitAnnotation, toolbarModel.tool == .select {
            selectedAnnotationID = hitAnnotation.id
            interaction = .movingAnnotation(
                id: hitAnnotation.id,
                start: point,
                original: hitAnnotation
            )
            needsDisplay = true
            return
        }

        if selection.contains(point) {
            if mode == .ocr {
                // In OCR mode a drag inside the previous selection starts a
                // fresh area so a failed read can be retried anywhere. Wait
                // for real movement so a single click keeps the selection and
                // its status pill.
                interaction = .pressingOCR(start: point)
            } else {
                switch toolbarModel.tool {
                case .select:
                    selectedAnnotationID = nil
                    interaction = .moving(start: point, original: selection)
                case .text:
                    beginTextEditing(at: point, in: selection)
                default:
                    beginAnnotation(at: point, in: selection)
                }
            }
        } else {
            beginDraft(at: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        lastMousePoint = point
        if case .idle = interaction, isInsideToolbar(point) { return }

        switch interaction {
        case .pressingWindow(let start, _), .pressingOCR(let start):
            let distance = hypot(point.x - start.x, point.y - start.y)
            guard distance > 4 else { return }
            beginDraft(at: start)
            let rect = CGRect(
                x: min(start.x, point.x),
                y: min(start.y, point.y),
                width: abs(point.x - start.x),
                height: abs(point.y - start.y)
            ).intersection(bounds)
            selection = rect
            updateSizeModel()
            needsDisplay = true

        case .drafting(let start):
            let rect = CGRect(
                x: min(start.x, point.x),
                y: min(start.y, point.y),
                width: abs(point.x - start.x),
                height: abs(point.y - start.y)
            ).intersection(bounds)
            selection = rect
            updateSizeModel()
            needsDisplay = true

        case .moving(let start, let original):
            let dx = point.x - start.x
            let dy = point.y - start.y
            var rect = original.offsetBy(dx: dx, dy: dy)
            rect.origin.x = min(max(rect.origin.x, 0), bounds.width - rect.width)
            rect.origin.y = min(max(rect.origin.y, 0), bounds.height - rect.height)
            selection = rect
            updateSizeModel()
            positionToolbar()
            needsDisplay = true

        case .resizing(let handle, let original, let start):
            let dx = point.x - start.x
            let dy = point.y - start.y
            selection = resized(original, handle: handle, dx: dx, dy: dy)
            updateSizeModel()
            positionToolbar()
            needsDisplay = true

        case .drawing:
            guard let selection, var draft = draftAnnotation else { return }
            let local = CGPoint(
                x: min(max(point.x - selection.minX, 0), selection.width),
                y: min(max(point.y - selection.minY, 0), selection.height)
            )
            if draft.tool == .pen || draft.tool == .highlighter {
                draft.points.append(local)
            } else if draft.points.count >= 2 {
                draft.points[1] = local
            } else {
                draft.points.append(local)
            }
            draftAnnotation = draft
            needsDisplay = true

        case .movingAnnotation(let id, let start, let original):
            let dx = point.x - start.x
            let dy = point.y - start.y
            guard let index = annotations.firstIndex(where: { $0.id == id }) else { return }
            var moved = original
            moved.points = original.points.map {
                CGPoint(x: $0.x + dx, y: $0.y + dy)
            }
            if moved.textRect.width > 0 {
                moved.textRect.origin.x += dx
                moved.textRect.origin.y += dy
            }
            if let bend = moved.arrowBend {
                moved.arrowBend = CGPoint(x: bend.x + dx, y: bend.y + dy)
            }
            annotations[index] = moved
            needsDisplay = true

        case .bendingArrow(let id, let original):
            guard let selection,
                  let index = annotations.firstIndex(where: { $0.id == id }) else { return }
            let local = CGPoint(
                x: min(max(point.x - selection.minX, 0), selection.width),
                y: min(max(point.y - selection.minY, 0), selection.height)
            )
            var updated = original
            updated.arrowBend = local
            annotations[index] = updated
            needsDisplay = true

        case .resizingAnnotationEnd(let id, let handle, let original):
            guard let selection,
                  handle != .center,
                  let index = annotations.firstIndex(where: { $0.id == id }) else { return }
            let local = CGPoint(
                x: min(max(point.x - selection.minX, 0), selection.width),
                y: min(max(point.y - selection.minY, 0), selection.height)
            )
            var first = original.points.first ?? .zero
            var last = original.points.last ?? .zero
            if handle == .start {
                first = local
            } else {
                last = local
            }
            var updated = original
            updated.points = [first, last]
            annotations[index] = updated
            needsDisplay = true

        case .idle:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        lastMousePoint = point
        debugLog(
            "mouseUp \(point) tool=\(toolbarModel.tool.rawValue) interaction=\(String(describing: interaction)) selection=\(String(describing: selection))"
        )

        if case .idle = interaction, isInsideToolbar(point) { return }

        switch interaction {
        case .pressingWindow(_, let window):
            selection = window.frame.intersection(bounds)
            hoveredWindow = nil
            updateSizeModel()
            showToolbarIfNeeded()
            needsDisplay = true
            if mode == .ocr {
                copyRecognizedText()
            }

        case .drafting(let start):
            let dx = abs(point.x - start.x)
            let dy = abs(point.y - start.y)
            if dx < 6 || dy < 6 {
                selection = nil
                removeToolbar()
                removeOCRStatus()
            } else {
                showToolbarIfNeeded()
            }
            updateSizeModel()
            needsDisplay = true
            if mode == .ocr, selection != nil {
                copyRecognizedText()
            }

        case .drawing:
            let draftTool = draftAnnotation?.tool
            let draftStart = draftAnnotation?.points.first
            let countBefore = annotations.count
            if let draft = draftAnnotation {
                if draft.tool == .redact, let selection {
                    let start = draft.points.first ?? .zero
                    let end = draft.points.last ?? start
                    let rect = CGRect(
                        x: min(start.x, end.x),
                        y: min(start.y, end.y),
                        width: abs(start.x - end.x),
                        height: abs(start.y - end.y)
                    )
                    if rect.width > 6, rect.height > 6 {
                        var final = draft
                        final.points = [
                            rect.origin,
                            CGPoint(x: rect.maxX, y: rect.maxY)
                        ]
                        if final.redactionStyle != .solid {
                            final.redactionImage = RedactionRenderer.makeImage(
                                captured: captured,
                                scale: scale,
                                selection: selection,
                                localRect: rect,
                                style: final.redactionStyle
                            )
                            if final.redactionImage == nil {
                                final.redactionStyle = .solid
                            }
                        }
                        annotations.append(final)
                    }
                } else if hasMeaningfulExtent(draft) {
                    annotations.append(draft)
                }
            }
            draftAnnotation = nil
            if annotations.count > countBefore,
               let draftTool,
               [CaptureTool.arrow, .line, .rectangle, .ellipse, .redact].contains(draftTool),
               let last = annotations.last {
                selectedAnnotationID = last.id
                toolbarModel.tool = .select
            } else if annotations.count == countBefore,
                      let draftStart,
                      let selection,
                      let hit = annotation(
                        at: CGPoint(
                            x: selection.minX + draftStart.x,
                            y: selection.minY + draftStart.y
                        ),
                        in: selection
                      ) {
                // Clicked an existing annotation without dragging: select it
                // so it can be moved or edited, whichever tool was active.
                selectedAnnotationID = hit.id
                toolbarModel.tool = .select
            }
            updateSizeModel()
            needsDisplay = true

        case .resizing:
            if mode == .ocr {
                copyRecognizedText()
            }
        case .pressingOCR:
            // A plain click inside an existing OCR selection keeps it alive.
            break
        case .moving, .movingAnnotation, .resizingAnnotationEnd, .bendingArrow, .idle:
            break
        }

        interaction = .idle
        // Redraw after the interaction ends so the magnifier disappears as
        // soon as the pointer is up, even for move/resize releases.
        needsDisplay = true
        positionToolbar()
        updateHover(at: point)
        updateCursor(at: point)
        updateCursorHint(at: point)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        lastMousePoint = point
        updateHover(at: point)
        updateCursor(at: point)
        updateCursorHint(at: point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    func updateHoverAtCurrentMouse() {
        guard let window else { return }
        let screenPoint = NSEvent.mouseLocation
        let windowPoint = window.convertPoint(fromScreen: screenPoint)
        let point = convert(windowPoint, from: nil)
        lastMousePoint = point
        updateHover(at: point)
        updateCursor(at: point)
        updateCursorHint(at: point)
    }

    private func updateHover(at point: CGPoint) {
        if selection != nil {
            if hoveredWindow != nil {
                hoveredWindow = nil
                needsDisplay = true
            }
            return
        }

        switch interaction {
        case .idle:
            break
        case .pressingWindow:
            return
        default:
            if hoveredWindow != nil {
                hoveredWindow = nil
                needsDisplay = true
            }
            return
        }

        let found = windowUnder(point)
        if found?.id != hoveredWindow?.id {
            hoveredWindow = found
            needsDisplay = true
        }
    }

    private func windowUnder(_ point: CGPoint) -> HoverWindowInfo? {
        hoverWindows.first(where: { $0.frame.contains(point) })
    }

    private func isInsideToolbar(_ point: CGPoint) -> Bool {
        guard let toolbarHost else { return false }
        return toolbarHost.frame.contains(point)
    }

    private func ensureCursorHint() -> CursorHintView {
        if let cursorHint {
            return cursorHint
        }
        let hint = CursorHintView(frame: .zero)
        addSubview(hint)
        cursorHint = hint
        return hint
    }

    private func hintText() -> String {
        let hoverName = hoveredWindow.map { String($0.owner.prefix(26)) }
        switch mode {
        case .screenshot:
            if let hoverName {
                return "Click “\(hoverName)” to capture   ·   or drag"
            }
            return "Drag to select an area   ·   or click a window   ·   esc"
        case .ocr:
            if let hoverName {
                return "Click “\(hoverName)” to copy text   ·   or drag"
            }
            return "Drag to select text   ·   or click a window   ·   esc"
        case .video:
            if let hoverName {
                return "Click “\(hoverName)” to record   ·   or drag"
            }
            return "Drag to record an area   ·   or click a window   ·   esc"
        case .gif:
            if let hoverName {
                return "Click “\(hoverName)” to record GIF   ·   or drag"
            }
            return "Drag to record a GIF   ·   or click a window   ·   esc"
        case .scroll:
            if let hoverName {
                return "Click “\(hoverName)” to scroll-capture   ·   or drag"
            }
            return "Drag to select the area to scroll-capture   ·   or click a window   ·   esc"
        }
    }

    private func updateCursorHint(at point: CGPoint) {
        guard selection == nil, case .idle = interaction else {
            cursorHint?.isHidden = true
            return
        }

        let hint = ensureCursorHint()
        hint.setText(hintText())
        hint.isHidden = false

        let gap: CGFloat = 16
        let size = hint.frame.size
        var origin = CGPoint(x: point.x + gap, y: point.y + gap)
        if origin.x + size.width > bounds.width - 8 {
            origin.x = point.x - gap - size.width
        }
        if origin.y + size.height > bounds.height - 8 {
            origin.y = point.y - gap - size.height
        }
        origin.x = min(max(origin.x, 8), bounds.width - size.width - 8)
        origin.y = min(max(origin.y, 8), bounds.height - size.height - 8)
        hint.frame.origin = origin
    }

    // MARK: Selection helpers

    private func beginDraft(at point: CGPoint) {
        annotations.removeAll()
        draftAnnotation = nil
        selectedAnnotationID = nil
        removeToolbar()
        removeOCRStatus()
        hoveredWindow = nil
        cursorHint?.isHidden = true
        lastMousePoint = point
        selection = CGRect(origin: point, size: .zero)
        interaction = .drafting(start: point)
        updateSizeModel()
        needsDisplay = true
    }

    private func beginAnnotation(at point: CGPoint, in selection: CGRect) {
        selectedAnnotationID = nil
        let local = CGPoint(
            x: min(max(point.x - selection.minX, 0), selection.width),
            y: min(max(point.y - selection.minY, 0), selection.height)
        )
        draftAnnotation = Annotation(
            tool: toolbarModel.tool,
            points: [local],
            color: toolbarModel.color,
            lineWidth: toolbarModel.lineWidth,
            strokeStyle: toolbarModel.strokeStyle,
            redactionStyle: toolbarModel.redactionStyle,
            sketch: toolbarModel.sketchEnabled,
            sketchRoughness: SketchRoughness.named(SettingsStore.shared.sketchRoughness),
            sketchSeed: UInt64.random(in: 1...UInt64.max)
        )
        interaction = .drawing
        needsDisplay = true
    }

    // MARK: Text editing

    private func beginTextEditing(at point: CGPoint, in selection: CGRect) {
        if isEditingText {
            commitTextEditor()
        }
        textEditOriginal = nil
        textEditOriginalIndex = nil
        selectedAnnotationID = nil

        let box = TextEditorBox(
            textColor: toolbarModel.color,
            fontSize: toolbarModel.textFontSize,
            fontName: toolbarModel.sketchEnabled
                ? SketchFont.named(SettingsStore.shared.sketchFontName).fontName
                : nil
        )
        box.textView.onCommit = { [weak self] in
            self?.commitTextEditor()
        }
        box.textView.onCancel = { [weak self] in
            self?.cancelTextEditor()
        }

        var origin = point
        let size = box.frame.size
        if origin.x + size.width > bounds.width - 8 {
            origin.x = point.x - size.width
        }
        if origin.y + size.height > bounds.height - 8 {
            origin.y = point.y - size.height
        }
        origin.x = max(8, min(origin.x, bounds.width - size.width - 8))
        origin.y = max(8, min(origin.y, bounds.height - size.height - 8))
        box.frame.origin = origin

        addSubview(box)
        textEditor = box
        isEditingText = true
        window?.makeFirstResponder(box.textView)
    }

    private func beginEditingExistingText(_ annotation: Annotation, in selection: CGRect) {
        guard annotation.tool == .text else { return }
        if let index = annotations.firstIndex(where: { $0.id == annotation.id }) {
            annotations.remove(at: index)
            textEditOriginalIndex = index
        } else {
            textEditOriginalIndex = nil
        }
        textEditOriginal = annotation
        selectedAnnotationID = nil

        toolbarModel.textFontSize = annotation.fontSize

        let rect = annotation.textRect.width > 1
            ? annotation.textRect
            : CGRect(
                origin: annotation.points.first ?? .zero,
                size: CGSize(width: 220, height: 44)
            )
        let box = TextEditorBox(
            textColor: annotation.color,
            fontSize: annotation.fontSize,
            fontName: annotation.fontName
        )
        box.textView.string = annotation.text ?? ""
        box.frame = CGRect(
            x: selection.minX + rect.minX,
            y: selection.minY + rect.minY,
            width: rect.width,
            height: rect.height
        )
        box.growHeightIfNeeded()
        box.textView.onCommit = { [weak self] in
            self?.commitTextEditor()
        }
        box.textView.onCancel = { [weak self] in
            self?.cancelTextEditor()
        }

        addSubview(box)
        textEditor = box
        isEditingText = true
        toolbarModel.tool = .text
        window?.makeFirstResponder(box.textView)
        needsDisplay = true
    }

    private func commitTextEditor() {
        guard let box = textEditor, let selection else { return }
        let text = box.string.trimmingCharacters(in: .whitespacesAndNewlines)
        let localRect = CGRect(
            x: box.frame.minX - selection.minX,
            y: box.frame.minY - selection.minY,
            width: box.frame.width,
            height: box.frame.height
        )
        let fontSize = box.fontSize
        let color = box.textColor
        let image = TextImageRenderer.makeImage(
            text: text,
            fontSize: fontSize,
            color: color,
            size: localRect.size,
            padding: TextEditorBox.textPadding,
            fontName: box.fontName
        )
        let insertionIndex = textEditOriginalIndex
        textEditOriginal = nil
        textEditOriginalIndex = nil
        removeTextEditor()

        guard !text.isEmpty else {
            updateSizeModel()
            needsDisplay = true
            return
        }

        var newAnnotation = Annotation(
            tool: .text,
            points: [
                CGPoint(
                    x: localRect.minX + TextEditorBox.textPadding.width,
                    y: localRect.minY + TextEditorBox.textPadding.height
                )
            ],
            color: color,
            lineWidth: 1,
            text: text,
            fontSize: fontSize,
            textRect: localRect,
            textImage: image
        )
        newAnnotation.fontName = box.fontName
        newAnnotation.sketch = box.fontName != nil
        if let insertionIndex, insertionIndex >= 0, insertionIndex <= annotations.count {
            annotations.insert(newAnnotation, at: insertionIndex)
        } else {
            annotations.append(newAnnotation)
        }
        selectedAnnotationID = newAnnotation.id
        toolbarModel.tool = .select
        updateSizeModel()
        needsDisplay = true
    }

    private func cancelTextEditor() {
        let original = textEditOriginal
        let insertionIndex = textEditOriginalIndex
        textEditOriginal = nil
        textEditOriginalIndex = nil
        removeTextEditor()
        toolbarModel.tool = .select
        if let original {
            if let insertionIndex, insertionIndex >= 0, insertionIndex <= annotations.count {
                annotations.insert(original, at: insertionIndex)
            } else {
                annotations.append(original)
            }
            updateSizeModel()
            needsDisplay = true
        }
    }

    private func removeTextEditor() {
        guard let box = textEditor else { return }
        textEditor = nil
        isEditingText = false
        box.removeFromSuperview()
        window?.makeFirstResponder(self)
    }

    private func resized(_ original: CGRect, handle: Handle, dx: CGFloat, dy: CGFloat) -> CGRect {
        var minX = original.minX
        var maxX = original.maxX
        var minY = original.minY
        var maxY = original.maxY

        switch handle {
        case .topLeft:
            minX += dx; minY += dy
        case .top:
            minY += dy
        case .topRight:
            maxX += dx; minY += dy
        case .right:
            maxX += dx
        case .bottomRight:
            maxX += dx; maxY += dy
        case .bottom:
            maxY += dy
        case .bottomLeft:
            minX += dx; maxY += dy
        case .left:
            minX += dx
        }

        let minimum: CGFloat = 8
        // Clamp only the edges this handle moves. The opposite edge stays
        // fixed, so dragging a handle past the opposite side stops at the
        // minimum size instead of pushing the whole selection or inverting it.
        switch handle {
        case .topLeft, .bottomLeft, .left:
            minX = max(0, min(minX, original.maxX - minimum))
        case .topRight, .bottomRight, .right:
            maxX = min(bounds.width, max(maxX, original.minX + minimum))
        case .top, .bottom:
            break
        }
        switch handle {
        case .topLeft, .topRight, .top:
            minY = max(0, min(minY, original.maxY - minimum))
        case .bottomLeft, .bottomRight, .bottom:
            maxY = min(bounds.height, max(maxY, original.minY + minimum))
        case .left, .right:
            break
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func point(for handle: Handle, in rect: CGRect) -> CGPoint {
        let unit = handle.point
        return CGPoint(
            x: rect.minX + unit.x * rect.width,
            y: rect.minY + unit.y * rect.height
        )
    }

    private func handle(at point: CGPoint, in rect: CGRect) -> Handle? {
        for handle in Handle.allCases {
            let center = self.point(for: handle, in: rect)
            if abs(point.x - center.x) <= 7, abs(point.y - center.y) <= 7 {
                return handle
            }
        }
        return nil
    }

    private func updateCursor(at point: CGPoint) {
        if let textEditor, let cursor = textEditor.resizeCursor(at: point) {
            cursor.set()
            return
        }
        guard let selection else {
            if hoveredWindow != nil {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.crosshair.set()
            }
            return
        }

        if toolbarModel.tool == .select,
           let (arrowHandle, _) = arrowHandle(at: point, in: selection) {
            if arrowHandle == .center {
                NSCursor.openHand.set()
            } else {
                NSCursor.crosshair.set()
            }
            return
        }

        if let handle = handle(at: point, in: selection) {
            switch handle {
            case .left, .right:
                NSCursor.resizeLeftRight.set()
            case .top, .bottom:
                NSCursor.resizeUpDown.set()
            default:
                NSCursor.crosshair.set()
            }
            return
        }

        if selection.contains(point), toolbarModel.tool == .select {
            NSCursor.openHand.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    private func localBounds(of annotation: Annotation) -> CGRect {
        switch annotation.tool {
        case .text:
            if annotation.textRect.width > 1 {
                return annotation.textRect
            }
            let origin = annotation.points.first ?? .zero
            let size = annotation.textImage?.size
                ?? CGSize(width: 160, height: annotation.fontSize + 12)
            return CGRect(origin: origin, size: size)
        case .redact:
            guard let first = annotation.points.first,
                  let last = annotation.points.last else { return .zero }
            return rectFrom(first, last)
        case .select:
            return .zero
        default:
            guard let first = annotation.points.first else { return .zero }
            var rect = CGRect(origin: first, size: .zero)
            for point in annotation.points.dropFirst() {
                rect = rect.union(CGRect(origin: point, size: .zero))
            }
            if let bend = annotation.arrowBend {
                rect = rect.union(CGRect(origin: bend, size: .zero))
                if let control = arrowControlPoint(annotation) {
                    rect = rect.union(CGRect(origin: control, size: .zero))
                }
            }
            let padding = annotation.lineWidth / 2 + 4
            return rect.insetBy(dx: -padding, dy: -padding)
        }
    }

    private func drawAnnotationSelection(_ annotation: Annotation, in selection: CGRect) {
        let local = localBounds(of: annotation)
        guard local.width >= 1, local.height >= 1 else { return }
        let rect = local
            .offsetBy(dx: selection.minX, dy: selection.minY)
            .insetBy(dx: -2, dy: -2)

        NSColor.controlAccentColor.setStroke()
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.lineWidth = 1
        path.setLineDash([4, 3], count: 2, phase: 0)
        path.stroke()
    }

    private func annotation(at point: CGPoint, in selection: CGRect) -> Annotation? {
        let local = CGPoint(
            x: point.x - selection.minX,
            y: point.y - selection.minY
        )
        let hits = annotations.reversed().filter { annotationHit($0, at: local) }
        guard !hits.isEmpty else { return nil }
        // Prefer a direct hit (arrow/line/pen/text/redaction, or a shape's
        // border) over a hollow rectangle/ellipse's interior, so an arrow
        // drawn inside a rectangle stays selectable. If only the interior
        // was hit, fall back to the topmost shape so it still moves normally.
        return hits.first(where: { isPreciseHit($0, at: local) }) ?? hits.first
    }

    private func isPreciseHit(_ annotation: Annotation, at point: CGPoint) -> Bool {
        guard annotation.tool == .rectangle || annotation.tool == .ellipse else {
            return true
        }
        guard let first = annotation.points.first,
              let last = annotation.points.last else { return true }
        let rect = rectFrom(first, last)
        let tolerance = max(8, annotation.lineWidth + 6)
        let innerWidth = rect.width - tolerance * 2
        let innerHeight = rect.height - tolerance * 2
        guard innerWidth > 0, innerHeight > 0 else { return true }
        let inner = CGRect(
            x: rect.minX + tolerance,
            y: rect.minY + tolerance,
            width: innerWidth,
            height: innerHeight
        )
        return !inner.contains(point)
    }

    private func isArrowLike(_ annotation: Annotation) -> Bool {
        annotation.tool == .arrow || annotation.tool == .line
    }

    private func arrowControlPoint(_ annotation: Annotation) -> CGPoint? {
        guard let bend = annotation.arrowBend,
              let first = annotation.points.first,
              let last = annotation.points.last else { return nil }
        return CGPoint(
            x: 2 * bend.x - (first.x + last.x) / 2,
            y: 2 * bend.y - (first.y + last.y) / 2
        )
    }

    private func arrowHandlePoints(
        _ annotation: Annotation,
        in selection: CGRect
    ) -> [(ArrowHandle, CGPoint)] {
        guard isArrowLike(annotation),
              annotation.points.count >= 2,
              let first = annotation.points.first,
              let last = annotation.points.last else { return [] }

        let start = CGPoint(x: selection.minX + first.x, y: selection.minY + first.y)
        let end = CGPoint(x: selection.minX + last.x, y: selection.minY + last.y)
        let bend = annotation.arrowBend ?? CGPoint(
            x: (first.x + last.x) / 2,
            y: (first.y + last.y) / 2
        )
        let center = CGPoint(x: selection.minX + bend.x, y: selection.minY + bend.y)
        return [(.start, start), (.center, center), (.end, end)]
    }

    private func arrowHandle(
        at point: CGPoint,
        in selection: CGRect
    ) -> (ArrowHandle, Annotation)? {
        guard toolbarModel.tool == .select,
              let id = selectedAnnotationID,
              let annotation = annotations.first(where: { $0.id == id }),
              isArrowLike(annotation) else {
            return nil
        }

        for (handle, center) in arrowHandlePoints(annotation, in: selection) {
            if abs(point.x - center.x) <= 9, abs(point.y - center.y) <= 9 {
                return (handle, annotation)
            }
        }
        return nil
    }

    private func drawArrowHandles(_ annotation: Annotation, in selection: CGRect) {
        for (handle, center) in arrowHandlePoints(annotation, in: selection) {
            let radius: CGFloat = handle == .center ? 4.5 : 4
            let rect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
            shadow.shadowBlurRadius = 4
            shadow.shadowOffset = .zero
            shadow.set()

            let dot = NSBezierPath(ovalIn: rect)
            if handle == .center {
                NSColor.controlAccentColor.setFill()
            } else {
                NSColor.white.setFill()
            }
            dot.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor.controlAccentColor.setStroke()
            let border = NSBezierPath(ovalIn: rect)
            border.lineWidth = 1.2
            border.stroke()
        }
    }

    private func annotationHit(_ annotation: Annotation, at point: CGPoint) -> Bool {
        switch annotation.tool {
        case .text:
            let rect = localBounds(of: annotation)
            guard rect.width > 0 else { return false }
            return rect.insetBy(dx: -4, dy: -4).contains(point)

        case .redact:
            return localBounds(of: annotation).contains(point)

        case .line, .arrow:
            guard annotation.points.count >= 2,
                  let first = annotation.points.first,
                  let last = annotation.points.last else { return false }
            let tolerance = max(10, annotation.lineWidth + 6)

            if let control = arrowControlPoint(annotation) {
                var previous = first
                let samples = 28
                for index in 1...samples {
                    let t = CGFloat(index) / CGFloat(samples)
                    let inverse = 1 - t
                    let current = CGPoint(
                        x: inverse * inverse * first.x
                            + 2 * inverse * t * control.x
                            + t * t * last.x,
                        y: inverse * inverse * first.y
                            + 2 * inverse * t * control.y
                            + t * t * last.y
                    )
                    if distance(from: point, to: previous, current) <= tolerance {
                        return true
                    }
                    previous = current
                }
                return false
            }

            for index in 1..<annotation.points.count {
                if distance(
                    from: point,
                    to: annotation.points[index - 1],
                    annotation.points[index]
                ) <= tolerance {
                    return true
                }
            }
            return false

        case .rectangle:
            guard let first = annotation.points.first,
                  let last = annotation.points.last else { return false }
            let rect = rectFrom(first, last)
            let tolerance = max(8, annotation.lineWidth + 6)
            return rect.insetBy(dx: -tolerance, dy: -tolerance).contains(point)

        case .ellipse:
            guard let first = annotation.points.first,
                  let last = annotation.points.last else { return false }
            let rect = rectFrom(first, last)
            guard rect.width > 1, rect.height > 1 else { return false }
            let tolerance = max(8, annotation.lineWidth + 6)
            return rect.insetBy(dx: -tolerance, dy: -tolerance).contains(point)

        case .pen, .highlighter:
            guard !annotation.points.isEmpty else { return false }
            let tolerance = max(10, annotation.lineWidth + 6)
            if annotation.points.count == 1 {
                return distance(from: point, to: annotation.points[0], annotation.points[0]) <= tolerance
            }
            for index in 1..<annotation.points.count {
                if distance(
                    from: point,
                    to: annotation.points[index - 1],
                    annotation.points[index]
                ) <= tolerance {
                    return true
                }
            }
            return false

        case .select:
            return false
        }
    }

    private func rectFrom(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(
            x: min(a.x, b.x),
            y: min(a.y, b.y),
            width: abs(a.x - b.x),
            height: abs(a.y - b.y)
        )
    }

    private func distance(from point: CGPoint, to a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else {
            return hypot(point.x - a.x, point.y - a.y)
        }
        let t = max(0, min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / lengthSquared))
        let projection = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
        return hypot(point.x - projection.x, point.y - projection.y)
    }

    private func hasMeaningfulExtent(_ annotation: Annotation) -> Bool {
        guard let first = annotation.points.first, let last = annotation.points.last else { return false }
        if annotation.tool == .pen || annotation.tool == .highlighter {
            guard annotation.points.count > 1 else { return false }
            var length: CGFloat = 0
            for index in 1..<annotation.points.count {
                let a = annotation.points[index - 1]
                let b = annotation.points[index]
                length += hypot(b.x - a.x, b.y - a.y)
            }
            return length > 2
        }
        return abs(last.x - first.x) > 2 || abs(last.y - first.y) > 2
    }

    // MARK: Toolbar actions

    private func handleToolbarAction(_ action: ToolbarAction) {
        debugLog(
            "toolbar action=\(String(describing: action)) tool=\(toolbarModel.tool.rawValue) interaction=\(String(describing: interaction)) selection=\(String(describing: selection)) annotations=\(annotations.count)"
        )
        switch action {
        case .undo:
            if isEditingText {
                cancelTextEditor()
                return
            }
            guard !annotations.isEmpty else { return }
            let removed = annotations.removeLast()
            if removed.id == selectedAnnotationID {
                selectedAnnotationID = nil
            }
            updateSizeModel()
            needsDisplay = true

        case .cancel:
            finish(.cancel)

        case .confirm:
            if isEditingText {
                // First click finishes the text edit; copy on a later,
                // deliberate Copy press instead of closing immediately.
                commitTextEditor()
                return
            }
            confirm()
        }
    }

    /// Stops any running or scheduled OCR read.
    private func cancelOCRRead() {
        ocrPendingRead?.cancel()
        ocrPendingRead = nil
        ocrJob?.cancel()
        ocrJob = nil
    }

    private func copyRecognizedText(after delay: TimeInterval) {
        cancelOCRRead()
        guard selection != nil else { return }
        showOCRStatus()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.ocrPendingRead = nil
            self.copyRecognizedText()
        }
        ocrPendingRead = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func copyRecognizedText() {
        cancelOCRRead()
        guard let selection, selection.width > 1, selection.height > 1 else {
            NSSound.beep()
            return
        }

        let pixelWidth = Int((selection.width * scale).rounded())
        let pixelHeight = Int((selection.height * scale).rounded())
        guard pixelWidth > 0, pixelHeight > 0 else {
            NSSound.beep()
            return
        }
        let cropRect = CGRect(
            x: (selection.minX * scale).rounded(),
            y: (selection.minY * scale).rounded(),
            width: CGFloat(pixelWidth),
            height: CGFloat(pixelHeight)
        ).integral
        guard let crop = captured.cropping(to: cropRect) else {
            NSSound.beep()
            return
        }

        showOCRStatus()
        ocrGeneration += 1
        let generation = ocrGeneration
        let job = TextRecognitionJob()
        ocrJob = job
        Task { @MainActor [weak self] in
            let outcome: Result<TextRecognitionResult, Error> = await Task.detached(
                priority: .userInitiated
            ) {
                Result { try TextRecognizer.recognize(in: crop, job: job) }
            }.value
            guard let self, !self.hasFinished, self.ocrGeneration == generation else {
                return
            }
            self.ocrJob = nil
            switch outcome {
            case .failure(let error):
                if error is CancellationError { return }
                self.ocrStatusModel?.status = .failed
                self.refreshOCRStatusLayout()
                NSSound.beep()
            case .success(let recognized):
                guard !recognized.isEmpty else {
                    self.ocrStatusModel?.status = .noText
                    self.refreshOCRStatusLayout()
                    NSSound.beep()
                    return
                }
                self.finish(.copiedText(recognized))
            }
        }
    }

    private func confirm() {
        guard let selection, selection.width > 1, selection.height > 1 else {
            NSSound.beep()
            return
        }

        switch mode {
        case .screenshot:
            guard let image = ImageExporter.render(
                captured: captured,
                scale: scale,
                selection: selection,
                annotations: annotations
            ) else {
                NSSound.beep()
                return
            }
            finish(.screenshot(image))
        case .ocr:
            // OCR confirms itself when text is recognized; ignore image copy.
            NSSound.beep()
        case .video:
            finish(.video(rect: selection, screen: screen, scale: scale))
        case .gif:
            finish(.gif(rect: selection, screen: screen, scale: scale))
        case .scroll:
            finish(.scroll(rect: selection, screen: screen, scale: scale))
        }
    }

    private func saveImage() {
        guard mode == .screenshot,
              let selection,
              selection.width > 1,
              selection.height > 1,
              let image = ImageExporter.render(
                  captured: captured,
                  scale: scale,
                  selection: selection,
                  annotations: annotations
              ),
              let data = ImageExporter.pngData(from: image) else {
            NSSound.beep()
            return
        }

        let folder = SettingsStore.shared.saveFolder
        let url = SaveLocation.imageURL(in: folder)
        do {
            try FileManager.default.createDirectory(
                atPath: folder,
                withIntermediateDirectories: true
            )
            try data.write(to: url)
        } catch {
            NSSound.beep()
            return
        }
        finish(.savedImage(url))
    }

    private func finish(_ result: OverlayResult) {
        guard !hasFinished else { return }
        hasFinished = true
        cancelOCRRead()
        let summary: String
        switch result {
        case .screenshot(let image):
            summary = "screenshot \(Int(image.size.width))x\(Int(image.size.height))"
        case .savedImage(let url):
            summary = "savedImage \(url.lastPathComponent)"
        case .copiedText(let result):
            summary = "copiedText lines=\(result.lineCount) chars=\(result.formattedText(keepLineBreaks: true).count)"
        case .video(let rect, _, let scale):
            summary = "video rect=\(rect) scale=\(scale)"
        case .gif(let rect, _, let scale):
            summary = "gif rect=\(rect) scale=\(scale)"
        case .scroll(let rect, _, let scale):
            summary = "scroll rect=\(rect) scale=\(scale)"
        case .cancel:
            summary = "cancel"
        }
        debugLog(
            "finish tool=\(toolbarModel.tool.rawValue) interaction=\(String(describing: interaction)) selection=\(String(describing: selection)) annotations=\(annotations.count) result=\(summary)"
        )
        onResult?(result)
    }

    // MARK: Keyboard

    func handleKey(_ event: NSEvent) -> Bool {
        if isEditingText {
            return false
        }

        let shortcutFlags = event.modifierFlags.intersection([.command, .control, .option])
        if shortcutFlags.isEmpty, mode == .screenshot {
            switch event.keyCode {
            case 9: // V
                toolbarModel.tool = .select
                return true
            case 0: // A
                toolbarModel.tool = .arrow
                return true
            case 37: // L
                toolbarModel.selectShape(.line)
                return true
            case 15: // R
                toolbarModel.selectShape(.rectangle)
                return true
            case 31: // O
                toolbarModel.selectShape(.ellipse)
                return true
            case 1: // S
                toolbarModel.cycleShape()
                return true
            case 35: // P
                toolbarModel.tool = .pen
                return true
            case 4: // H
                toolbarModel.tool = .highlighter
                return true
            case 17: // T
                toolbarModel.tool = .text
                return true
            case 11: // B
                toolbarModel.tool = .redact
                return true
            case 2: // D
                if toolbarModel.tool == .redact {
                    toolbarModel.cycleRedactionStyle()
                } else {
                    toolbarModel.cycleStrokeStyle()
                }
                return true
            case 18: // 1
                toolbarModel.colorIndex = 0
                return true
            case 19: // 2
                toolbarModel.colorIndex = 1
                return true
            case 20: // 3
                toolbarModel.colorIndex = 2
                return true
            case 21: // 4
                toolbarModel.colorIndex = 3
                return true
            case 23: // 5
                toolbarModel.colorIndex = 4
                return true
            case 22: // 6
                toolbarModel.colorIndex = 5
                return true
            case 26: // 7
                toolbarModel.colorIndex = 6
                return true
            case 33: // [
                toolbarModel.stepWidth(-1)
                return true
            case 30: // ]
                toolbarModel.stepWidth(1)
                return true
            default:
                break
            }
        }

        switch event.keyCode {
        case 53: // esc
            if selectedAnnotationID != nil {
                selectedAnnotationID = nil
                needsDisplay = true
                return true
            }
            finish(.cancel)
            return true
        case 36, 76: // return / keypad enter
            confirm()
            return true
        case 51, 117: // delete / forward delete
            guard let id = selectedAnnotationID,
                  let index = annotations.firstIndex(where: { $0.id == id }) else {
                return false
            }
            annotations.remove(at: index)
            selectedAnnotationID = nil
            updateSizeModel()
            needsDisplay = true
            return true
        case 8 where event.modifierFlags.contains(.command): // cmd-c (⌘⇧C is not an OCR shortcut)
            if event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command] {
                confirm()
            }
            return true
        case 1 where event.modifierFlags.contains(.command): // cmd-s
            if event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command] {
                saveImage()
            }
            return true
        case 6 where event.modifierFlags.contains(.command): // cmd-z
            guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command] else {
                return true
            }
            guard !annotations.isEmpty else { return true }
            let removed = annotations.removeLast()
            if removed.id == selectedAnnotationID {
                selectedAnnotationID = nil
            }
            updateSizeModel()
            needsDisplay = true
            return true
        case 123, 124, 125, 126:
            nudgeSelection(event)
            return true
        default:
            return false
        }
    }

    private func nudgeSelection(_ event: NSEvent) {
        let amount: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        switch event.keyCode {
        case 123: dx = -amount
        case 124: dx = amount
        case 125: dy = amount
        case 126: dy = -amount
        default: break
        }

        if let id = selectedAnnotationID,
           let index = annotations.firstIndex(where: { $0.id == id }) {
            var annotation = annotations[index]
            annotation.points = annotation.points.map {
                CGPoint(x: $0.x + dx, y: $0.y + dy)
            }
            if annotation.textRect.width > 0 {
                annotation.textRect.origin.x += dx
                annotation.textRect.origin.y += dy
            }
            if let bend = annotation.arrowBend {
                annotation.arrowBend = CGPoint(x: bend.x + dx, y: bend.y + dy)
            }
            annotations[index] = annotation
            needsDisplay = true
            return
        }

        guard var rect = selection else { return }
        rect.origin.x += dx
        rect.origin.y += dy
        rect.origin.x = min(max(rect.origin.x, 0), bounds.width - rect.width)
        rect.origin.y = min(max(rect.origin.y, 0), bounds.height - rect.height)
        selection = rect
        updateSizeModel()
        if mode == .ocr {
            // Wait until the arrow keys pause so one read runs, not one per press.
            copyRecognizedText(after: 0.25)
        } else {
            positionToolbar()
        }
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if !handleKey(event) {
            super.keyDown(with: event)
        }
    }

    // MARK: Demo

    func applyDemoPreset() {
        let width = bounds.width * 0.52
        let height = bounds.height * 0.5
        selection = CGRect(
            x: bounds.width * 0.22,
            y: bounds.height * 0.22,
            width: width,
            height: height
        )

        let local = CGRect(origin: .zero, size: selection!.size)
        let sketch = SettingsStore.shared.sketchEnabled
        let roughness = SketchRoughness.named(SettingsStore.shared.sketchRoughness)
        annotations = [
            Annotation(
                tool: .rectangle,
                points: [
                    CGPoint(x: local.width * 0.1, y: local.height * 0.18),
                    CGPoint(x: local.width * 0.55, y: local.height * 0.5)
                ],
                color: Palette.colors[0],
                lineWidth: Palette.lineWidths[1],
                sketch: sketch,
                sketchRoughness: roughness,
                sketchSeed: 0xD3A0
            ),
            Annotation(
                tool: .arrow,
                points: [
                    CGPoint(x: local.width * 0.2, y: local.height * 0.82),
                    CGPoint(x: local.width * 0.78, y: local.height * 0.58)
                ],
                color: Palette.colors[4],
                lineWidth: Palette.lineWidths[1],
                sketch: sketch,
                sketchRoughness: roughness,
                sketchSeed: 0xA44E
            ),
            Annotation(
                tool: .ellipse,
                points: [
                    CGPoint(x: local.width * 0.62, y: local.height * 0.16),
                    CGPoint(x: local.width * 0.92, y: local.height * 0.44)
                ],
                color: Palette.colors[3],
                lineWidth: Palette.lineWidths[1],
                strokeStyle: .dashed
            )
        ]

        // Cover part of the synthetic window title so the pixelation is
        // visibly demonstrated instead of hiding over a flat dark area.
        let redactRect = CGRect(
            x: local.width * 0.28,
            y: 3,
            width: local.width * 0.28,
            height: 24
        )
        if let redaction = RedactionRenderer.makeImage(
            captured: captured,
            scale: scale,
            selection: selection!,
            localRect: redactRect,
            style: .pixelate
        ) {
            annotations.append(
                Annotation(
                    tool: .redact,
                    points: [
                        CGPoint(x: redactRect.minX, y: redactRect.minY),
                        CGPoint(x: redactRect.maxX, y: redactRect.maxY)
                    ],
                    color: .black,
                    lineWidth: 1,
                    redactionStyle: .pixelate,
                    redactionImage: redaction
                )
            )
        }

        let fontName = SketchFont.named(SettingsStore.shared.sketchFontName).fontName
        let textSize = CGSize(width: 190, height: 52)
        let textRect = CGRect(x: 34, y: 26, width: textSize.width, height: textSize.height)
        if let textImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 24,
            color: Palette.colors[0],
            size: textSize,
            padding: TextEditorBox.textPadding,
            fontName: fontName
        ) {
            annotations.append(
                Annotation(
                    tool: .text,
                    points: [
                        CGPoint(
                            x: textRect.minX + TextEditorBox.textPadding.width,
                            y: textRect.minY + TextEditorBox.textPadding.height
                        )
                    ],
                    color: Palette.colors[0],
                    lineWidth: 1,
                    text: "Fix this",
                    fontSize: 24,
                    textRect: textRect,
                    textImage: textImage,
                    fontName: fontName
                )
            )
        }

        updateSizeModel()
        toolbarModel.tool = .arrow
        toolbarModel.colorIndex = 4
        cursorHint?.isHidden = true
        showToolbarIfNeeded()
        needsDisplay = true
    }
}
