import AppKit
import SwiftUI

struct ModeBarView: View {
    let shortcut: String
    let onScreenshot: () -> Void
    let onVideo: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            ModeBarButton(
                symbol: "camera.viewfinder",
                title: "Screenshot",
                action: onScreenshot
            )
            ModeBarButton(
                symbol: "record.circle",
                title: "Video",
                action: onVideo
            )
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.black.opacity(0.8))
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 7)
        .environment(\.colorScheme, .dark)
        .help("Press \(shortcut) again or Esc to close")
    }
}

private struct ModeBarButton: View {
    let symbol: String
    let title: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(hovering ? .white : .white.opacity(0.9))
            .padding(.horizontal, 12)
            .frame(height: 33)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(hovering ? Color.white.opacity(0.13) : Color.white.opacity(0.045))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

final class ModeBarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ModeBarController: NSObject, NSWindowDelegate {
    private let panel: ModeBarPanel
    private var eventMonitor: Any?
    private var hasClosed = false

    private let onScreenshot: () -> Void
    private let onVideo: () -> Void
    private let onCancel: () -> Void

    init(
        shortcut: String,
        onScreenshot: @escaping () -> Void,
        onVideo: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onScreenshot = onScreenshot
        self.onVideo = onVideo
        self.onCancel = onCancel

        panel = ModeBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 45),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        let view = ModeBarView(
            shortcut: shortcut,
            onScreenshot: { [weak self] in self?.finish(self?.onScreenshot) },
            onVideo: { [weak self] in self?.finish(self?.onVideo) }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self

        panel.setContentSize(hosting.fittingSize)
    }

    func show(near point: NSPoint) {
        let size = panel.frame.size
        let screen = CaptureService.screen(containing: point)
        let visible = screen.visibleFrame

        var origin = NSPoint(
            x: point.x - size.width / 2,
            y: point.y + 26
        )
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        panel.setFrameOrigin(origin)

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.09
            panel.animator().alphaValue = 1
        }

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            switch event.keyCode {
            case 53: // esc
                self.finish(self.onCancel)
                return nil
            case 36, 76, 49: // return, keypad enter, space
                self.finish(self.onScreenshot)
                return nil
            default:
                return event
            }
        }
    }

    func close() {
        guard !hasClosed else { return }
        hasClosed = true
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
        panel.orderOut(nil)
    }

    private func finish(_ action: (() -> Void)?) {
        guard !hasClosed else { return }
        let action = action
        close()
        action?()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !hasClosed else { return }
        finish(onCancel)
    }
}
