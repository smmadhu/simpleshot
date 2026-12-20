import AppKit
import SimpleShotKit
import SwiftUI

@MainActor
final class ScrollingCaptureSession {
    private let screen: NSScreen
    private let rect: CGRect
    private var stitcher: VerticalScrollStitcher?
    private var task: Task<Void, Never>?
    private var running = false

    var onProgress: ((Int) -> Void)?

    init(screen: NSScreen, rect: CGRect) {
        self.screen = screen
        self.rect = rect
    }

    func start() {
        guard !running else { return }
        running = true
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 220_000_000)
            while let self, self.running, !Task.isCancelled {
                let frame = try? await CaptureService.captureRegion(
                    screen: self.screen,
                    rect: self.rect,
                    includeCursor: false
                )
                // Finish/cancel may have run while the capture was in flight.
                guard self.running, !Task.isCancelled else { return }
                if let frame {
                    if self.stitcher == nil {
                        self.stitcher = VerticalScrollStitcher(image: frame)
                    } else {
                        self.stitcher?.addFrame(frame)
                    }
                    self.onProgress?(self.stitcher?.pixelHeight ?? frame.height)
                }
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
        }
    }

    var hasCapturedFrame: Bool { stitcher != nil }

    private func stopCapturing() {
        running = false
        task?.cancel()
        task = nil
    }

    /// Synchronous finish used by legacy callers. Returns nil if no frame has
    /// been captured yet (for example Finish pressed during the initial delay).
    func finish() -> CGImage? {
        stopCapturing()
        return stitcher?.makeImage()
    }

    /// Readiness-safe finish: stops further polling and, when no frame has been
    /// captured yet, captures the selected region once so an immediate Finish
    /// still copies an image instead of failing. Callers should await this
    /// from a Task; `finish()` remains for compatibility.
    func finishAsync() async -> CGImage? {
        stopCapturing()
        if stitcher == nil,
           let frame = try? await CaptureService.captureRegion(
               screen: screen,
               rect: rect,
               includeCursor: false
           ) {
            stitcher = VerticalScrollStitcher(image: frame)
        }
        return stitcher?.makeImage()
    }

    func cancel() {
        stopCapturing()
        stitcher = nil
    }
}

@MainActor
final class ScrollCapturePillModel: ObservableObject {
    @Published var height: Int = 0
}

private struct ScrollCapturePillView: View {
    @ObservedObject var model: ScrollCapturePillModel
    let onFinish: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "arrow.up.and.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))

            Text("Scrolling capture")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 16)

            Text("\(model.height) px")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .frame(minWidth: 55, alignment: .leading)

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 16)

            Button(action: onFinish) {
                Text("Finish")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(Color.accentColor)
                    )
            }
            .buttonStyle(.plain)

            Button(action: onCancel) {
                Text("Cancel")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.84))
                .background(Capsule().fill(.ultraThinMaterial))
                .clipShape(Capsule())
        )
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        .environment(\.colorScheme, .dark)
    }
}

@MainActor
final class ScrollCapturePillController {
    private let panel: NSPanel
    private let screen: NSScreen
    private let selection: CGRect
    private let model = ScrollCapturePillModel()

    init(
        screen: NSScreen,
        selection: CGRect,
        onFinish: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screen = screen
        self.selection = selection
        let view = ScrollCapturePillView(
            model: model,
            onFinish: onFinish,
            onCancel: onCancel
        )
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear

        let size = hosting.fittingSize
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    func show() {
        // Place the pill just above the selected pane (or below it when there
        // is no room above), clamped inside the screen's visible area.
        let origin = ScrollPillPlacement.origin(
            selection: selection,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            panelSize: panel.frame.size
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    func update(height: Int) {
        model.height = height
    }

    func close() {
        panel.orderOut(nil)
        panel.contentView = nil
    }
}
