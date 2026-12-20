import AVFoundation
import AppKit
import CoreMedia
import ScreenCaptureKit
import SimpleShotKit

final class VideoRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    enum RecorderError: LocalizedError {
        case setupFailed
        case displayNotFound
        case noFrames
        case writeFailed

        var errorDescription: String? {
            switch self {
            case .setupFailed:
                return "The video writer could not be created."
            case .displayNotFound:
                return "The display could not be found by ScreenCaptureKit."
            case .noFrames:
                return "No video frames were captured."
            case .writeFailed:
                return "The recording could not be saved."
            }
        }
    }

    let outputURL: URL

    private let sourceRect: CGRect
    private let screen: NSScreen
    private let scale: CGFloat
    private let fps: Int
    private let includeCursor: Bool
    private let onFinish: (Result<URL, Error>) -> Void

    private let queue = DispatchQueue(label: "app.simpleshot.SimpleShot.video-writer")
    private var stream: SCStream?
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?

    private var sessionStarted = false
    private var isStopping = false
    private var didFinish = false
    private var didComplete = false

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
        self.scale = scale
        self.fps = max(15, min(60, fps))
        self.includeCursor = includeCursor
        self.onFinish = onFinish

        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let url = SaveLocation.recordingURL(in: folder, fileExtension: "mp4")
        try? FileManager.default.removeItem(at: url)
        outputURL = url
    }

    func start() async throws {
        let width = evenPixelSize(sourceRect.width * scale)
        let height = evenPixelSize(sourceRect.height * scale)
        guard width >= 8, height >= 8 else { throw RecorderError.setupFailed }

        let bitrate = min(30_000_000, max(6_000_000, width * height * 5))
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoExpectedSourceFrameRateKey: fps
            ]
        ]

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        input.mediaTimeScale = CMTimeScale(fps)

        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )

        guard writer.canAdd(input) else { throw RecorderError.setupFailed }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? RecorderError.setupFailed
        }

        self.writer = writer
        self.input = input
        self.adaptor = adaptor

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
            configuration.width = width
            configuration.height = height
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: Int32(fps))
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = includeCursor
            configuration.captureResolution = .best
            configuration.scalesToFit = false
            configuration.colorSpaceName = CGColorSpace.sRGB
            configuration.queueDepth = 6

            let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await stream.startCapture()
            self.stream = stream
        } catch {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            self.writer = nil
            self.input = nil
            self.adaptor = nil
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
        guard type == .screen, !isStopping else { return }
        guard let writer else { return }
        if writer.status == .failed {
            isStopping = true
            finishWriter()
            Task {
                try? await stream.stopCapture()
            }
            return
        }
        guard writer.status == .writing else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if !sessionStarted {
            writer.startSession(atSourceTime: time)
            sessionStarted = true
        }

        guard let adaptor, let input, input.isReadyForMoreMediaData else { return }
        guard adaptor.append(pixelBuffer, withPresentationTime: time) else {
            return
        }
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

        guard let writer else {
            complete(.failure(RecorderError.setupFailed))
            return
        }

        guard sessionStarted else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            complete(.failure(RecorderError.noFrames))
            return
        }

        guard writer.status == .writing else {
            try? FileManager.default.removeItem(at: outputURL)
            complete(.failure(writer.error ?? RecorderError.writeFailed))
            return
        }

        input?.markAsFinished()
        // Retain the recorder until AVAssetWriter calls back, otherwise the
        // completion could be dropped if the coordinator releases its reference
        // immediately after stop().
        writer.finishWriting { [self] in
            if writer.status == .completed {
                complete(.success(outputURL))
            } else {
                try? FileManager.default.removeItem(at: outputURL)
                complete(.failure(writer.error ?? RecorderError.writeFailed))
            }
        }
    }

    private func complete(_ result: Result<URL, Error>) {
        queue.async { [self] in
            guard !didComplete else { return }
            didComplete = true
            let handler = onFinish
            DispatchQueue.main.async {
                handler(result)
            }
        }
    }

    private func evenPixelSize(_ value: CGFloat) -> Int {
        let rounded = max(2, Int(value.rounded()))
        return rounded % 2 == 0 ? rounded : rounded - 1
    }
}
