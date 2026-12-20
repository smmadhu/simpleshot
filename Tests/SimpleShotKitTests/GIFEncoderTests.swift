import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import SimpleShotKit

@Suite("AnimatedGIFEncoder")
struct GIFEncoderTests {
    private func image(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGImage {
        var bytes = [UInt8]()
        for _ in 0..<64 {
            bytes += [UInt8(red * 255), UInt8(green * 255), UInt8(blue * 255), 255]
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: 32,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    @Test func encodesAnimatedGIF() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-gif-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }

        let frames = [image(1, 0, 0), image(0, 1, 0)]
        try AnimatedGIFEncoder.encode(frames: frames, frameDelay: 0.1, to: url)

        #expect(FileManager.default.fileExists(atPath: url.path))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetType(source) as String? == "com.compuserve.gif")
        #expect(CGImageSourceGetCount(source) == 2)

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
        #expect(abs((delay ?? 0) - 0.1) < 0.02)
    }

    @Test func preservesFifteenFPSTiming() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-gif-15fps-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }

        try AnimatedGIFEncoder.encode(
            frames: [image(1, 0, 0)],
            frameDelay: 1.0 / 15.0,
            to: url
        )
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
        #expect(abs((delay ?? 0) - 1.0 / 15.0) < 0.02)
    }

    @Test func writesFramesIncrementallyAndFinalizesFewerThanMaximum() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-gif-stream-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try AnimatedGIFWriter(url: url, maxFrames: 20, frameDelay: 0.1)
        writer.addFrame(image(1, 0, 0))
        writer.addFrame(image(0, 1, 0))
        writer.addFrame(image(0, 0, 1))
        try writer.finish()

        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetCount(source) == 3)
    }

    @Test func capsStreamingWriterAtMaximumFrames() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-gif-cap-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try AnimatedGIFWriter(url: url, maxFrames: 2, frameDelay: 0.1)
        writer.addFrame(image(1, 0, 0))
        writer.addFrame(image(0, 1, 0))
        writer.addFrame(image(0, 0, 1))
        writer.addFrame(image(1, 1, 0))
        try writer.finish()

        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetCount(source) == 2)
    }

    @Test func streamingWriterRejectsFinishingWithNoFrames() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-gif-noframes-\(UUID().uuidString).gif")
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try AnimatedGIFWriter(url: url, maxFrames: 10, frameDelay: 0.1)
        #expect(throws: GIFEncoderError.self) {
            try writer.finish()
        }
    }

    @Test func rejectsEmptyFrames() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("simpleshot-empty-\(UUID().uuidString).gif")
        #expect(throws: GIFEncoderError.self) {
            try AnimatedGIFEncoder.encode(frames: [], frameDelay: 0.1, to: url)
        }
    }
}
