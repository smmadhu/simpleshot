import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum GIFEncoderError: LocalizedError {
    case noFrames
    case writeFailed

    public var errorDescription: String? {
        switch self {
        case .noFrames:
            return "No GIF frames were captured."
        case .writeFailed:
            return "The GIF could not be saved."
        }
    }
}

/// Incrementally adds frames to an animated GIF file, so recording does not
/// keep raw frames in memory until Stop is pressed.
public final class AnimatedGIFWriter {
    public let url: URL

    private let destination: CGImageDestination
    private let frameProperties: [CFString: Any]
    private let maxFrames: Int
    private var frameCount = 0
    private var finished = false

    public init(url: URL, maxFrames: Int, frameDelay: Double) throws {
        guard maxFrames > 0 else { throw GIFEncoderError.noFrames }
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.gif.identifier as CFString,
            maxFrames,
            nil
        ) else {
            throw GIFEncoderError.writeFailed
        }
        self.url = url
        self.destination = destination
        self.maxFrames = maxFrames

        let fileProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0
            ]
        ]
        CGImageDestinationSetProperties(destination, fileProperties as CFDictionary)

        let delay = max(0.02, frameDelay)
        frameProperties = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: delay,
                kCGImagePropertyGIFUnclampedDelayTime: delay
            ]
        ]
    }

    public func addFrame(_ image: CGImage) {
        guard !finished, frameCount < maxFrames else { return }
        CGImageDestinationAddImage(destination, image, frameProperties as CFDictionary)
        frameCount += 1
    }

    public func finish() throws {
        guard !finished else { return }
        guard frameCount > 0 else { throw GIFEncoderError.noFrames }
        finished = true
        guard CGImageDestinationFinalize(destination) else {
            throw GIFEncoderError.writeFailed
        }
    }
}

/// Encodes a sequence of frames into an animated GIF with ImageIO.
public enum AnimatedGIFEncoder {
    public static func encode(
        frames: [CGImage],
        frameDelay: Double,
        to url: URL
    ) throws {
        guard !frames.isEmpty else { throw GIFEncoderError.noFrames }
        let writer = try AnimatedGIFWriter(
            url: url,
            maxFrames: frames.count,
            frameDelay: frameDelay
        )
        for frame in frames {
            writer.addFrame(frame)
        }
        try writer.finish()
    }
}
