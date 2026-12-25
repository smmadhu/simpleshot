import AppKit
import SimpleShotKit
import SwiftUI

@MainActor
final class CaptureCoordinator {
    static let shared = CaptureCoordinator()

    private enum RecordingFormat {
        case video
        case gif
    }

    private let settings = SettingsStore.shared

    private var modeBar: ModeBarController?
    private var overlay: CaptureOverlayController?
    private var videoRecorder: VideoRecorder?
    private var gifRecorder: GifRecorder?
    private var stopPill: RecordingPillController?
    private var scrollSession: ScrollingCaptureSession?
    private var scrollPill: ScrollCapturePillController?
    private var gifLimitTask: Task<Void, Never>?
    private var previousApp: NSRunningApplication?
    private var activeRecordingID: UUID?
    private var isPreparingRecording = false
    private var stopRequestedWhilePreparing = false
    // Keep recorders alive until their finish callback runs (video
    // finalization is async and the recorder calls back with a weak self).
    private var finishingVideoRecorders: [UUID: VideoRecorder] = [:]
    private var finishingGifRecorders: [UUID: GifRecorder] = [:]

    private(set) var isRecording = false
    var onRecordingStateChange: ((Bool) -> Void)?
    var onOpenSettings: (() -> Void)?

    private init() {}

    // MARK: Entry points

    func hotKeyPressed() {
        if isPreparingRecording {
            stopRecording()
            return
        }
        if isRecording {
            stopRecording()
            return
        }
        if scrollSession != nil {
            finishScrollingCapture()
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
        // If the command palette is already up, treat the hotkey as a toggle.
        closeModeBar()
        rememberPreviousApp()

        let bar = ModeBarController(
            shortcut: settings.shortcut.displayString,
            onCommand: { [weak self] command in
                guard let self else { return }
                self.modeBar = nil
                self.runPaletteCommand(command)
            },
            onCancel: { [weak self] in
                guard let self else { return }
                self.modeBar = nil
                self.restorePreviousApp()
            },
            onResign: { [weak self] in
                self?.modeBar = nil
                self?.previousApp = nil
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

    func recordGIF() {
        beginCapture(.gif)
    }

    func scrollingCapture() {
        beginCapture(.scroll)
    }

    private func runPaletteCommand(_ command: PaletteCommand) {
        switch command {
        case .screenshot:
            beginCapture(.screenshot)
        case .video:
            beginCapture(.video)
        case .gif:
            beginCapture(.gif)
        case .ocr:
            beginCapture(.ocr)
        case .scroll:
            beginCapture(.scroll)
        case .settings:
            // The Settings window stays frontmost, so a palette-captured
            // previous app is no longer the app to restore to later.
            previousApp = nil
            onOpenSettings?()
        }
    }

    // MARK: Capture

    private func beginCapture(_ mode: OverlayMode) {
        if mode == .ocr {
            // Load the text models while the user is still choosing an area.
            TextRecognizer.warmUp()
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.scrollSession != nil {
                self.cancelScrollingCapture()
            }
            self.rememberPreviousApp()
            NSApp.activate(ignoringOtherApps: true)
            guard ScreenPermission.ensure() else {
                self.restorePreviousApp()
                return
            }

            // Let the palette / menu fully disappear before grabbing pixels.
            try? await Task.sleep(nanoseconds: 100_000_000)

            let screen = self.screenUnderMouse()
            do {
                let captured = try await CaptureService.capture(
                    screen: screen,
                    includeCursor: self.settings.includeCursor
                )
                let controller = CaptureOverlayController(
                    captured: captured,
                    mode: mode
                ) { [weak self] result in
                    self?.handle(result)
                }
                self.overlay = controller
                controller.show()
            } catch {
                ScreenPermission.showCaptureFailure(error)
                self.restorePreviousApp()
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

        case .copiedText(let result):
            let keepLineBreaks = settings.ocrKeepLineBreaks
            let text = result.formattedText(keepLineBreaks: keepLineBreaks)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if settings.copySound {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
            restorePreviousApp()
            let hasOnlyCodes = result.textLines.isEmpty && !result.codes.isEmpty
            ToastController.shared.show(
                icon: hasOnlyCodes ? "qrcode.viewfinder" : "text.viewfinder",
                tint: Color(red: 0.16, green: 0.42, blue: 0.95),
                message: result.copyToastMessage(keepLineBreaks: keepLineBreaks),
                on: screenUnderMouse()
            )

        case .video(let rect, let screen, let scale):
            restorePreviousApp()
            startRecording(rect: rect, screen: screen, scale: scale, format: .video)

        case .gif(let rect, let screen, let scale):
            restorePreviousApp()
            startRecording(rect: rect, screen: screen, scale: scale, format: .gif)

        case .scroll(let rect, let screen, _):
            startScrollingCapture(rect: rect, screen: screen)

        case .cancel:
            restorePreviousApp()
        }
    }

    // MARK: Recording

    private func startRecording(
        rect: CGRect,
        screen: NSScreen,
        scale: CGFloat,
        format: RecordingFormat
    ) {
        Task { @MainActor [self] in
            guard !isPreparingRecording, !isRecording else { return }
            isPreparingRecording = true
            stopRequestedWhilePreparing = false
            let recordingID = UUID()
            activeRecordingID = recordingID

            // Make sure the selection overlay is gone before recording starts.
            try? await Task.sleep(nanoseconds: 120_000_000)

            if stopRequestedWhilePreparing {
                stopRequestedWhilePreparing = false
                isPreparingRecording = false
                activeRecordingID = nil
                return
            }

            let pill = RecordingPillController(
                screen: screen,
                startDate: Date(),
                limit: format == .gif ? GifRecorder.maxDuration : nil
            ) { [weak self] in
                self?.stopRecording()
            }
            // The pill must already be on screen when ScreenCaptureKit
            // enumerates windows during start(), otherwise the recorder does
            // not exclude our own pill and films the Stop control/timer.
            stopPill = pill
            pill.show()
            ToastController.shared.dismiss()

            do {
                switch format {
                case .video:
                    let recorder = try VideoRecorder(
                        folder: settings.saveFolder,
                        screen: screen,
                        rect: rect,
                        scale: scale,
                        fps: settings.videoFPS,
                        includeCursor: settings.videoCursor
                    ) { [weak self] result in
                        self?.recordingFinished(id: recordingID, format: .video, result: result)
                    }
                    videoRecorder = recorder
                    try await recorder.start()
                    guard activeRecordingID == recordingID else {
                        isPreparingRecording = false
                        return
                    }
                case .gif:
                    let recorder = try GifRecorder(
                        folder: settings.saveFolder,
                        screen: screen,
                        rect: rect,
                        scale: scale,
                        fps: settings.gifFPS,
                        includeCursor: settings.videoCursor
                    ) { [weak self] result in
                        self?.recordingFinished(id: recordingID, format: .gif, result: result)
                    }
                    gifRecorder = recorder
                    try await recorder.start()
                    guard activeRecordingID == recordingID else {
                        isPreparingRecording = false
                        return
                    }
                }

                isPreparingRecording = false
                isRecording = true
                onRecordingStateChange?(true)
                if stopRequestedWhilePreparing {
                    // Stop was pressed while the recorder was starting.
                    stopRequestedWhilePreparing = false
                    stopRecording()
                    return
                }
                if format == .gif {
                    startGIFLimitTimer()
                }
            } catch {
                isPreparingRecording = false
                stopRequestedWhilePreparing = false
                if activeRecordingID == recordingID {
                    activeRecordingID = nil
                }
                gifLimitTask?.cancel()
                gifLimitTask = nil
                if let url = videoRecorder?.outputURL {
                    try? FileManager.default.removeItem(at: url)
                }
                if let url = gifRecorder?.outputURL {
                    try? FileManager.default.removeItem(at: url)
                }
                videoRecorder = nil
                gifRecorder = nil
                isRecording = false
                onRecordingStateChange?(false)
                pill.close()
                if stopPill != nil {
                    stopPill = nil
                }
                showRecordingError(error)
            }
        }
    }

    func stopRecording() {
        if isPreparingRecording {
            // The pill is already visible while the recorder starts; honor
            // Stop once startup completes instead of ignoring it.
            stopRequestedWhilePreparing = true
            return
        }
        guard isRecording else { return }

        let stoppingID = activeRecordingID
        activeRecordingID = nil
        gifLimitTask?.cancel()
        gifLimitTask = nil
        isRecording = false
        onRecordingStateChange?(false)
        stopPill?.close()
        stopPill = nil

        if let gifRecorder {
            self.gifRecorder = nil
            if let stoppingID {
                finishingGifRecorders[stoppingID] = gifRecorder
            }
            gifRecorder.stop()
            return
        }

        if let videoRecorder {
            self.videoRecorder = nil
            if let stoppingID {
                finishingVideoRecorders[stoppingID] = videoRecorder
            }
            videoRecorder.stop()
        }
    }

    private func recordingFinished(
        id: UUID,
        format: RecordingFormat,
        result: Result<URL, Error>
    ) {
        finishingVideoRecorders.removeValue(forKey: id)
        finishingGifRecorders.removeValue(forKey: id)
        if activeRecordingID == id {
            let wasRecording = isRecording
            activeRecordingID = nil
            isPreparingRecording = false
            stopRequestedWhilePreparing = false
            gifLimitTask?.cancel()
            gifLimitTask = nil
            isRecording = false
            stopPill?.close()
            stopPill = nil
            switch format {
            case .video:
                videoRecorder = nil
            case .gif:
                gifRecorder = nil
            }
            if wasRecording {
                onRecordingStateChange?(false)
            }
        }
        completeRecording(result, format: format)
    }

    private func startGIFLimitTimer() {
        gifLimitTask?.cancel()
        let nanoseconds = UInt64(GifRecorder.maxDuration * 1_000_000_000)
        gifLimitTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled, let self, self.isRecording, self.gifRecorder != nil else {
                return
            }
            self.stopRecording()
        }
    }

    private func completeRecording(_ result: Result<URL, Error>, format: RecordingFormat) {
        let screen = screenUnderMouse()
        switch result {
        case .success(let url):
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([url as NSURL])
            // A previous recording finishing late must not show a toast over
            // a recording that has already started.
            guard !isRecording, !isPreparingRecording else { return }
            let isGIF = format == .gif
            ToastController.shared.show(
                icon: isGIF ? "photo.stack" : "video.fill",
                tint: Color(red: 1, green: 0.27, blue: 0.23),
                message: "\(isGIF ? "GIF" : "Recording") saved to \(SaveLocation.folderName(of: url))",
                on: screen,
                actionTitle: "Show"
            ) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        case .failure(let error):
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = format == .gif
                ? "Couldn’t save the GIF"
                : "Couldn’t save the recording"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func showRecordingError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t start recording"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    // MARK: Scrolling capture

    private func startScrollingCapture(rect: CGRect, screen: NSScreen) {
        Task { @MainActor [self] in
            if scrollSession != nil {
                cancelScrollingCapture()
            }
            try? await Task.sleep(nanoseconds: 160_000_000)
            // Hand focus back so the person can scroll the content underneath.
            restorePreviousApp()

            let session = ScrollingCaptureSession(screen: screen, rect: rect)
            let pill = ScrollCapturePillController(
                screen: screen,
                selection: rect,
                onFinish: { [weak self] in self?.finishScrollingCapture() },
                onCancel: { [weak self] in self?.cancelScrollingCapture() }
            )
            scrollSession = session
            scrollPill = pill
            pill.show()
            ToastController.shared.dismiss()
            session.onProgress = { [weak self] height in
                self?.scrollPill?.update(height: height)
            }
            session.start()
        }
    }

    private func finishScrollingCapture() {
        guard let session = scrollSession else { return }
        scrollSession = nil
        scrollPill?.close()
        scrollPill = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            guard let cgImage = await session.finishAsync() else {
                NSSound.beep()
                return
            }
            let image = NSImage(
                cgImage: cgImage,
                size: NSSize(width: CGFloat(cgImage.width), height: CGFloat(cgImage.height))
            )
            ImageExporter.copyToPasteboard(image)
            if self.settings.copySound {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
            ToastController.shared.show(
                icon: "arrow.up.and.down",
                tint: Color(red: 0.16, green: 0.42, blue: 0.95),
                message: "Scrolling capture copied (\(cgImage.width) × \(cgImage.height))",
                on: self.screenUnderMouse()
            )
        }
    }

    private func cancelScrollingCapture() {
        scrollSession?.cancel()
        scrollSession = nil
        scrollPill?.close()
        scrollPill = nil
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

    func clearPreviousApp() {
        previousApp = nil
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
        ) { [weak self] result in
            self?.handle(result)
        }
        overlay = controller
        controller.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            controller.applyDemoPreset()
        }
    }

    func showDemoOCR() {
        guard let screen = NSScreen.main,
              let image = DemoImage.desktop(size: screen.frame.size, scale: 2) else {
            return
        }
        let captured = CapturedScreen(screen: screen, image: image, scale: 2, windows: [])
        let controller = CaptureOverlayController(
            captured: captured,
            mode: .ocr
        ) { [weak self] result in
            self?.handle(result)
        }
        overlay = controller
        controller.show()
    }

    func showModeBarDemo() {
        showModeBar(near: NSEvent.mouseLocation)
    }
}
