import AppKit

enum OverlayMode {
    case screenshot
    case ocr
    case video
    case gif
    case scroll
}

@MainActor
final class CaptureOverlayController {
    private let window: OverlayWindow
    private let overlayView: OverlayView
    private let capturedScreen: NSScreen
    private var eventMonitor: Any?
    private var onResult: ((OverlayResult) -> Void)?
    private var hasClosed = false

    init(
        captured: CapturedScreen,
        mode: OverlayMode,
        onResult: @escaping (OverlayResult) -> Void
    ) {
        self.onResult = onResult
        self.capturedScreen = captured.screen

        window = OverlayWindow(
            contentRect: captured.screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        overlayView = OverlayView(captured: captured, mode: mode)

        window.contentView = overlayView
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.acceptsMouseMovedEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        overlayView.onResult = { [weak self] result in
            self?.handle(result)
        }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.setFrame(capturedScreen.frame, display: false)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(overlayView)
        NSCursor.crosshair.set()

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, NSApp.isActive else { return event }
            if self.overlayView.handleKey(event) {
                return nil
            }
            return event
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.overlayView.updateHoverAtCurrentMouse()
        }
    }

    func applyDemoPreset() {
        overlayView.applyDemoPreset()
    }

    func cancel() {
        handle(.cancel)
    }

    func close() {
        guard !hasClosed else { return }
        hasClosed = true
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
        window.orderOut(nil)
        window.contentView = nil
        overlayView.onResult = nil
        onResult = nil
    }

    private func handle(_ result: OverlayResult) {
        guard !hasClosed else { return }
        let callback = onResult
        close()
        callback?(result)
    }
}
