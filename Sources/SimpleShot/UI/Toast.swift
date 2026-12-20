import AppKit
import SimpleShotKit
import SwiftUI

struct ToastView: View {
    let icon: String
    let tint: Color
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)

            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))

            if let actionTitle {
                Button(actionTitle) {
                    action?()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.leading, 3)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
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
final class ToastController {
    static let shared = ToastController()

    private var panel: NSPanel?
    private var dismissWork: DispatchWorkItem?

    func dismiss() {
        dismissWork?.cancel()
        dismissWork = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func show(
        icon: String,
        tint: Color = .green,
        message: String,
        on screen: NSScreen,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        dismissWork?.cancel()
        panel?.orderOut(nil)

        let view = ToastView(
            icon: icon,
            tint: tint,
            message: message,
            actionTitle: actionTitle,
            action: action
        )
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear

        let size = hosting.fittingSize
        let panel = NSPanel(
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
        panel.ignoresMouseEvents = action == nil
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let visible = screen.visibleFrame
        let minX = visible.minX + 8
        let maxX = max(minX, visible.maxX - size.width - 8)
        let x = min(max(visible.midX - size.width / 2, minX), maxX)
        let origin = NSPoint(
            x: x,
            y: visible.minY + 66
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        self.panel = panel

        let work = DispatchWorkItem { [weak self, weak panel] in
            panel?.orderOut(nil)
            if self?.panel === panel {
                self?.panel = nil
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (action == nil ? 2.2 : 5.0), execute: work)
    }
}

// MARK: - Recording pill

private struct RecordingPillView: View {
    let startDate: Date
    let limit: TimeInterval?
    let onStop: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Circle()
                .fill(Color(red: 1, green: 0.27, blue: 0.23))
                .frame(width: 8, height: 8)

            TimelineView(.periodic(from: startDate, by: 0.5)) { context in
                Text(timerText(elapsed: context.date.timeIntervalSince(startDate)))
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: timerMinimumWidth, alignment: .leading)
            }

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 16)

            Button(action: onStop) {
                Text("Stop")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(Color(red: 1, green: 0.27, blue: 0.23))
                    )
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

    private func timerText(elapsed: TimeInterval) -> String {
        RecordingPillClock.display(elapsed: elapsed, limit: limit)
    }

    private var timerMinimumWidth: CGFloat {
        let sample = RecordingPillClock.widthReferenceText(limit: limit)
        let font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .medium)
        let measured = ceil((sample as NSString).size(withAttributes: [.font: font]).width)
        let minimum: CGFloat = limit == nil ? 42 : 84
        return max(minimum, measured + 8)
    }
}

@MainActor
final class RecordingPillController {
    private let panel: NSPanel
    private let screen: NSScreen
    private let hosting: NSHostingView<RecordingPillView>

    init(
        screen: NSScreen,
        startDate: Date,
        limit: TimeInterval? = nil,
        onStop: @escaping () -> Void
    ) {
        self.screen = screen

        let view = RecordingPillView(startDate: startDate, limit: limit, onStop: onStop)
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        self.hosting = hosting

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
        // Re-measure after layout so the full elapsed / limit text fits.
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        if fitting.width > 1, fitting.height > 1 {
            panel.setContentSize(fitting)
        }

        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(
            NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.maxY - size.height - 14
            )
        )
        panel.orderFrontRegardless()
    }

    func close() {
        panel.orderOut(nil)
        panel.contentView = nil
    }
}
