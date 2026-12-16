import AppKit
import SwiftUI

@MainActor
final class CaptureCoordinator {
    static let shared = CaptureCoordinator()

    private let settings = SettingsStore.shared

    private var modeBar: ModeBarController?
    private var overlay: CaptureOverlayController?
    private var recorder: VideoRecorder?
    private var stopPill: RecordingPillController?
    private var previousApp: NSRunningApplication?

    private(set) var isRecording = false
    var onRecordingStateChange: ((Bool) -> Void)?

    private init() {}

    // MARK: Entry points

    func hotKeyPressed() {
        if isRecording {
            stopRecording()
            return
        }
        if overlay != nil {
            overlay?.cancel()
            return
        }
        if modeBar != nil {
            modeBar?.close()
            modeBar = nil
            restorePreviousApp()
            return
        }
        showModeBar()
    }

    func showModeBar() {
        showModeBar(near: NSEvent.mouseLocation)
    }

    func showModeBar(near point: NSPoint) {
        // If the mode bar is already up, treat the hotkey as a toggle.
        closeModeBar()
        rememberPreviousApp()

        let bar = ModeBarController(
            shortcut: settings.shortcut.displayString,
            onScreenshot: { [weak self] in
                guard let self else { return }
                self.modeBar = nil
                self.beginCapture(.screenshot)
            },
            onVideo: { [weak self] in
                guard let self else { return }
                self.modeBar = nil
                self.beginCapture(.video)
            },
            onCancel: { [weak self] in
                guard let self else { return }
                self.modeBar = nil
                self.restorePreviousApp()
            }
        )
        modeBar = bar
        bar.show(near: point)
    }

    func takeScreenshot() {
        beginCapture(.screenshot)
    }

    func recordVideo() {
        beginCapture(.video)
    }

    func stopRecording() {
        guard isRecording, let recorder else { return }

        isRecording = false
        onRecordingStateChange?(false)
        stopPill?.close()
        stopPill = nil

        recorder.stop { [weak self] result in
            guard let self else { return }
            self.recorder = nil
            let screen = self.screenUnderMouse()
            switch result {
            case .success(let url):
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.writeObjects([url as NSURL])
                ToastController.shared.show(
                    icon: "video.fill",
                    tint: Color(red: 1, green: 0.27, blue: 0.23),
                    message: "Recording saved to \(SaveLocation.folderName(of: url))",
                    on: screen,
                    actionTitle: "Show"
                ) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            case .failure(let error):
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "Couldn’t save the recording"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    // MARK: Capture

    private func beginCapture(_ mode: OverlayMode) {
        NSApp.activate(ignoringOtherApps: true)

        Task { @MainActor in
            guard ScreenPermission.ensure() else {
                restorePreviousApp()
                return
            }

            // Let the mode bar / menu fully disappear before grabbing pixels.
            try? await Task.sleep(nanoseconds: 100_000_000)

            let screen = screenUnderMouse()
            do {
                let captured = try await CaptureService.capture(
                    screen: screen,
                    includeCursor: settings.includeCursor
                )
                let controller = CaptureOverlayController(
                    captured: captured,
                    mode: mode
                ) { [weak self] result in
                    self?.handle(result)
                }
                overlay = controller
                controller.show()
            } catch {
                ScreenPermission.showCaptureFailure(error)
                restorePreviousApp()
            }
        }
    }

    private func handle(_ result: OverlayResult) {
        overlay = nil

        switch result {
        case .savedImage(let url):
            restorePreviousApp()
            ToastController.shared.show(
                icon: "photo.fill",
                tint: Color(red: 0.16, green: 0.42, blue: 0.95),
                message: "Image saved to \(SaveLocation.folderName(of: url))",
                on: screenUnderMouse(),
                actionTitle: "Show"
            ) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }

        case .screenshot(let image):
            ImageExporter.copyToPasteboard(image)
            if settings.copySound {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
            restorePreviousApp()
            ToastController.shared.show(
                icon: "checkmark.circle.fill",
                tint: .green,
                message: "Copied to clipboard",
                on: screenUnderMouse()
            )

        case .video(let rect, let screen, let scale):
            restorePreviousApp()
            startRecording(rect: rect, screen: screen, scale: scale)

        case .cancel:
            restorePreviousApp()
        }
    }

    private func startRecording(rect: CGRect, screen: NSScreen, scale: CGFloat) {
        Task { @MainActor in
            // Make sure the selection overlay is gone before recording starts.
            try? await Task.sleep(nanoseconds: 120_000_000)

            let recorder: VideoRecorder
            do {
                recorder = try VideoRecorder(
                    folder: settings.saveFolder,
                    screen: screen,
                    rect: rect,
                    scale: scale,
                    fps: settings.videoFPS,
                    includeCursor: settings.videoCursor
                )
            } catch {
                showRecordingError(error)
                return
            }

            // Show the pill before fetching shareable content so it can be
            // excluded from the recording.
            let pill = RecordingPillController(
                screen: screen,
                startDate: Date()
            ) { [weak self] in
                self?.stopRecording()
            }
            stopPill = pill
            pill.show()

            self.recorder = recorder
            isRecording = true
            onRecordingStateChange?(true)

            do {
                try await recorder.start()
            } catch {
                try? FileManager.default.removeItem(at: recorder.outputURL)
                self.recorder = nil
                isRecording = false
                onRecordingStateChange?(false)
                pill.close()
                stopPill = nil
                showRecordingError(error)
            }
        }
    }

    private func showRecordingError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t start recording"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    // MARK: Helpers

    private func screenUnderMouse() -> NSScreen {
        CaptureService.screen(containing: NSEvent.mouseLocation)
    }

    private func rememberPreviousApp() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        guard let frontmost,
              frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return
        }
        previousApp = frontmost
    }

    private func restorePreviousApp() {
        defer { previousApp = nil }
        guard let previousApp,
              previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return
        }
        previousApp.activate()
    }

    private func closeModeBar() {
        modeBar?.close()
        modeBar = nil
    }

    // MARK: Demo

    func showDemoOverlay() {
        guard let screen = NSScreen.main,
              let image = DemoImage.desktop(size: screen.frame.size, scale: 2) else {
            return
        }
        let captured = CapturedScreen(screen: screen, image: image, scale: 2, windows: [])
        let controller = CaptureOverlayController(
            captured: captured,
            mode: .screenshot
        ) { _ in }
        overlay = controller
        controller.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            controller.applyDemoPreset()
        }
    }

    func showModeBarDemo() {
        showModeBar(near: NSEvent.mouseLocation)
    }
}
