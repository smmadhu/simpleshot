import CoreGraphics
import Foundation

/// Stitches a sequence of screenshots of the same region into a taller image.
/// It detects vertical scroll directions from sampled pixel rows and appends or
/// prepends only the newly revealed rows.
public final class VerticalScrollStitcher {
    public let pixelWidth: Int
    public private(set) var pixelHeight: Int

    private let frameHeight: Int
    private let maxHeight: Int
    private let sampleColumns: Int
    private let sampleXs: [Int]
    private var stitched: [UInt8]
    private var previousGray: [UInt8]
    /// Row of the stitched image where the top of the previous frame sits.
    /// Tracking the viewport lets scrolling back over already-captured content
    /// move without appending or prepending duplicate rows.
    private var viewportTop = 0

    public init?(image: CGImage, maxHeight: Int = 20000) {
        guard let buffer = Self.rgbaBuffer(from: image) else { return nil }
        pixelWidth = buffer.width
        frameHeight = buffer.height
        pixelHeight = buffer.height
        self.maxHeight = max(buffer.height, maxHeight)
        stitched = buffer.pixels

        let columns = min(40, max(1, buffer.width))
        sampleColumns = columns
        if columns == 1 || buffer.width == 1 {
            sampleXs = [0]
        } else {
            sampleXs = (0..<columns).map { index in
                Int((Double(index) * Double(buffer.width - 1) / Double(columns - 1)).rounded())
            }
        }
        previousGray = Self.graySamples(pixels: buffer.pixels, width: buffer.width, height: buffer.height, xs: sampleXs)
    }

    /// Adds a new frame. Returns true when new rows were appended or prepended.
    @discardableResult
    public func addFrame(_ image: CGImage) -> Bool {
        guard image.width == pixelWidth, image.height == frameHeight,
              let buffer = Self.rgbaBuffer(from: image) else {
            return false
        }
        let currentGray = Self.graySamples(pixels: buffer.pixels, width: buffer.width, height: frameHeight, xs: sampleXs)
        guard Self.framesDiffer(previous: previousGray, current: currentGray, columns: sampleColumns, height: frameHeight) else {
            return false
        }

        let height = frameHeight
        let maxShift = min(height - 4, Int(Double(height) * 0.9))
        guard maxShift >= 1 else { return false }

        let identity = Self.overlapMatch(
            previous: previousGray,
            current: currentGray,
            previousOffset: 0,
            currentOffset: 0,
            overlap: height,
            columns: sampleColumns
        )

        // A match over a flat patch of pixels is not evidence of a scroll:
        // unrelated/localized changes can otherwise line up two blank bands.
        let minimumVariation = 0.5
        // Do not trust a match based on a tiny overlap (a large PageDown-style
        // jump can leave only a few rows in common).
        let minimumOverlap = max(4, Int(Double(height) * 0.1))
        var hasBest = false
        var bestShift = 0
        var bestIsDown = false
        var bestScore = Double.infinity
        // Track the runner-up so periodic/repeated content with several equally
        // good alignments is ignored instead of picking the smallest shift.
        var secondScore = Double.infinity

        func consider(shift: Int, isDown: Bool, score: Double, variation: Double) {
            guard score.isFinite else { return }
            // An exact pixel shift has near-zero error; a low-contrast gradient
            // can otherwise produce a small absolute error at the wrong shift.
            guard score <= max(1.0, variation * 0.35) else { return }
            if !hasBest || score < bestScore {
                if hasBest, shift != bestShift || isDown != bestIsDown {
                    secondScore = bestScore
                }
                hasBest = true
                bestShift = shift
                bestIsDown = isDown
                bestScore = score
            } else if shift != bestShift || isDown != bestIsDown {
                if score < secondScore {
                    secondScore = score
                }
            }
        }

        for shift in 1...maxShift {
            let overlap = height - shift
            guard overlap >= minimumOverlap else { continue }
            let down = Self.overlapMatch(
                previous: previousGray,
                current: currentGray,
                previousOffset: shift,
                currentOffset: 0,
                overlap: overlap,
                columns: sampleColumns
            )
            if down.variation >= minimumVariation {
                consider(
                    shift: shift,
                    isDown: true,
                    score: down.score,
                    variation: down.variation
                )
            }
            let up = Self.overlapMatch(
                previous: previousGray,
                current: currentGray,
                previousOffset: 0,
                currentOffset: shift,
                overlap: overlap,
                columns: sampleColumns
            )
            if up.variation >= minimumVariation {
                consider(
                    shift: shift,
                    isDown: false,
                    score: up.score,
                    variation: up.variation
                )
            }
        }

        guard hasBest else { return false }
        let shift = bestShift
        let chosenDown = bestIsDown
        let score = bestScore
        // The scrolled overlap must be a substantially better match than the
        // unchanged frame, not just an accidental low error on a small overlap.
        let threshold = min(10.0, identity.score * 0.5)
        guard shift > 0, score < threshold else { return false }
        // Require a clear winner over any other shift/direction. Repeated rows
        // and periodic layouts otherwise produce several zero-error matches; in
        // that case leaving the image alone is safer than corrupting it.
        let uniquenessMargin = max(1.5, score * 0.5)
        guard secondScore > score + uniquenessMargin else { return false }
        previousGray = currentGray

        let bytesPerRow = pixelWidth * 4
        if chosenDown {
            // Current frame top sits `shift` rows below the previous frame top.
            let newTop = viewportTop + shift
            let newBottom = newTop + frameHeight
            guard newBottom > pixelHeight else {
                // Scrolled back over rows that are already captured.
                viewportTop = newTop
                return false
            }
            let room = maxHeight - pixelHeight
            guard room > 0 else {
                viewportTop = newTop
                return false
            }
            let sourceRow = max(0, pixelHeight - newTop)
            let availableRows = frameHeight - sourceRow
            guard availableRows > 0 else {
                viewportTop = newTop
                return false
            }
            let rowsToAppend = min(availableRows, room)
            let startByte = sourceRow * bytesPerRow
            let endByte = min(buffer.pixels.count, startByte + rowsToAppend * bytesPerRow)
            guard startByte < endByte else {
                viewportTop = newTop
                return false
            }
            stitched.append(contentsOf: buffer.pixels[startByte..<endByte])
            pixelHeight += rowsToAppend
            viewportTop = newTop
            return true
        } else {
            // Current frame top sits `shift` rows above the previous frame top.
            let newTop = viewportTop - shift
            guard newTop < 0 else {
                // Scrolled back over rows that are already captured.
                viewportTop = newTop
                return false
            }
            // Only the rows above the known top are new; the rest of the
            // frame overlaps already captured rows.
            let prefixRows = min(-newTop, frameHeight)
            let prefix = Array(buffer.pixels.prefix(prefixRows * bytesPerRow))
            let maxBytes = maxHeight * bytesPerRow
            var combined = [UInt8]()
            combined.reserveCapacity(min(stitched.count + prefix.count, maxBytes))
            combined.append(contentsOf: prefix)
            combined.append(contentsOf: stitched)
            if combined.count > maxBytes {
                combined.removeLast(combined.count - maxBytes)
            }
            stitched = combined
            pixelHeight = stitched.count / bytesPerRow
            viewportTop = 0
            return true
        }
    }

    public func makeImage() -> CGImage? {
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        let data = Data(stitched)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: pixelWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private static func rgbaBuffer(from image: CGImage) -> (pixels: [UInt8], width: Int, height: Int)? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (pixels, width, height)
    }

    private static func graySamples(
        pixels: [UInt8],
        width: Int,
        height: Int,
        xs: [Int]
    ) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: xs.count * height)
        var outIndex = 0
        for y in 0..<height {
            let rowStart = y * width * 4
            for x in xs {
                let index = rowStart + x * 4
                let r = Int(pixels[index])
                let g = Int(pixels[index + 1])
                let b = Int(pixels[index + 2])
                result[outIndex] = UInt8((r * 77 + g * 151 + b * 28) >> 8)
                outIndex += 1
            }
        }
        return result
    }

    private static func framesDiffer(
        previous: [UInt8],
        current: [UInt8],
        columns: Int,
        height: Int
    ) -> Bool {
        guard previous.count == current.count, height > 0 else { return true }
        let sampleRows = min(height, 32)
        var total = 0
        var count = 0
        for sample in 0..<sampleRows {
            let y = sampleRows == 1 ? 0 : Int(Double(height - 1) * Double(sample) / Double(sampleRows - 1))
            let rowStart = y * columns
            for x in 0..<columns {
                let index = rowStart + x
                total += abs(Int(previous[index]) - Int(current[index]))
                count += 1
            }
        }
        guard count > 0 else { return true }
        return Double(total) / Double(count) > 1.5
    }

    private static func overlapMatch(
        previous: [UInt8],
        current: [UInt8],
        previousOffset: Int,
        currentOffset: Int,
        overlap: Int,
        columns: Int
    ) -> (score: Double, variation: Double) {
        guard overlap > 0 else { return (.infinity, 0) }
        let sampleRows = min(overlap, 24)
        var total = 0
        var sum = 0
        var sumSquares = 0
        var count = 0
        for sample in 0..<sampleRows {
            let y = sampleRows == 1 ? 0 : Int(Double(overlap - 1) * Double(sample) / Double(sampleRows - 1))
            let prevStart = (y + previousOffset) * columns
            let currStart = (y + currentOffset) * columns
            for x in 0..<columns {
                let value = Int(previous[prevStart + x])
                total += abs(value - Int(current[currStart + x]))
                sum += value
                sumSquares += value * value
                count += 1
            }
        }
        guard count > 0 else { return (.infinity, 0) }
        let mean = Double(sum) / Double(count)
        let variance = max(0, Double(sumSquares) / Double(count) - mean * mean)
        return (Double(total) / Double(count), variance.squareRoot())
    }
}
