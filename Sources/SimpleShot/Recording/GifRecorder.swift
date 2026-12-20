import AppKit
import CoreImage
import CoreMedia
import ScreenCaptureKit
import SimpleShotKit

final class GifRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    static let maxDuration: TimeInterval = 45

    enum RecorderError: LocalizedError {
        case setupFailed
        case displayNotFound
        case noFrames
        case writeFailed

        var errorDescription: String? {
            switch self {
            case .setupFailed:
                return "The GIF recorder could not be created."
            case .displayNotFound:
                return "The display could not be found by ScreenCaptureKit."
            case .noFrames:
                return "No GIF frames were captured."
            case .writeFailed:
                return "The GIF could not be saved."
            }
        }
    }

    let outputURL: URL

    private let sourceRect: CGRect
    private let screen: NSScreen
    private let fps: Int
    private let includeCursor: Bool
    private let outputWidth: Int
    private let outputHeight: Int
    private let maxFrames: Int
    private let onFinish: (Result<URL, Error>) -> Void

    private let queue = DispatchQueue(label: "app.simpleshot.SimpleShot.gif-writer")
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let writer: AnimatedGIFWriter
    private var stream: SCStream?
    private var frameCount = 0
    private var isStopping = false
    private var didFinish = false

    init(
        folder: String,
        screen: NSScreen,
        rect: CGRect,
        scale: CGFloat,
        fps: Int,
        includeCursor: Bool,
        onFinish: @escaping (Result<URL, Error>) -> Void
    ) throws {
        self.screen = screen
        self.sourceRect = rect
        let clampedFPS = max(5, min(15, fps))
        self.fps = clampedFPS
        self.includeCursor = includeCursor
        self.onFinish = onFinish

        let rawWidth = max(2, Int((rect.width * scale).rounded()))
        let rawHeight = max(2, Int((rect.height * scale).rounded()))
        guard rawWidth >= 8, rawHeight >= 8 else { throw RecorderError.setupFailed }
        let maxDimension = 960.0
        let factor = min(1.0, maxDimension / Double(max(rawWidth, rawHeight)))
        outputWidth = max(2, Int((Double(rawWidth) * factor).rounded()))
        outputHeight = max(2, Int((Double(rawHeight) * factor).rounded()))
        maxFrames = clampedFPS * Int(Self.maxDuration)

        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = SaveLocation.recordingURL(in: folder, fileExtension: "gif")
        try? FileManager.default.removeItem(at: url)
        outputURL = url
        do {
            writer = try AnimatedGIFWriter(
                url: url,
                maxFrames: maxFrames,
                frameDelay: 1.0 / Double(clampedFPS)
            )
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    func start() async throws {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
            guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
                throw RecorderError.displayNotFound
            }

            let pid = ProcessInfo.processInfo.processIdentifier
            let excluded = content.windows.filter {
                $0.owningApplication?.processID == pid
            }
            let filter = SCContentFilter(display: display, excludingWindows: excluded)

            let configuration = SCStreamConfiguration()
            configuration.sourceRect = sourceRect
            configuration.width = outputWidth
            configuration.height = outputHeight
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: Int32(fps))
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = includeCursor
            configuration.captureResolution = .best
            configuration.scalesToFit = false
            configuration.colorSpaceName = CGColorSpace.sRGB
            configuration.queueDepth = 4

            let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await stream.startCapture()
            self.stream = stream
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }

    func stop() {
        queue.async {
            guard !self.isStopping else { return }
            self.isStopping = true
        }

        let stream = self.stream
        Task {
            try? await stream?.stopCapture()
            self.queue.async {
                self.finishWriter()
            }
        }
    }

    // MARK: SCStreamOutput

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen, !isStopping, frameCount < maxFrames else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            return
        }
        writer.addFrame(cgImage)
        frameCount += 1
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async {
            guard !self.isStopping else { return }
            self.isStopping = true
            self.finishWriter()
        }
    }

    // MARK: Finishing

    private func finishWriter() {
        guard !didFinish else { return }
        didFinish = true

        guard frameCount > 0 else {
            try? FileManager.default.removeItem(at: outputURL)
            complete(.failure(RecorderError.noFrames))
            return
        }

        do {
            try writer.finish()
            complete(.success(outputURL))
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            complete(.failure(error))
        }
    }

    private func complete(_ result: Result<URL, Error>) {
        let handler = onFinish
        DispatchQueue.main.async {
            handler(result)
        }
    }
}
