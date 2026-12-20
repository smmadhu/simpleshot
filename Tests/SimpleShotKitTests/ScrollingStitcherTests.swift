import CoreGraphics
import Foundation
import Testing
@testable import SimpleShotKit

@Suite("VerticalScrollStitcher")
struct ScrollingStitcherTests {
    private func frame(width: Int, height: Int, colors: [UInt8]) -> CGImage {
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 4)
        for y in 0..<height {
            let value = colors[y]
            for _ in 0..<width {
                bytes.append(value)
                bytes.append(value)
                bytes.append(value)
                bytes.append(255)
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    private func rowValues(_ image: CGImage) -> [UInt8] {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { y in pixels[y * width * 4] }
    }

    @Test func appendsAndPrependsScrolledRows() throws {
        let baseColors: [UInt8] = Array(0..<10).map { UInt8($0 * 20 + 10) }
        let first = frame(width: 8, height: 10, colors: baseColors)
        let stitcher = try #require(VerticalScrollStitcher(image: first))

        // Identical frame should be ignored.
        #expect(stitcher.addFrame(first) == false)
        #expect(stitcher.pixelHeight == 10)

        // Scroll down by 3 rows: top of new frame is old row 3, plus 3 new rows.
        let scrolledColors = Array(baseColors[3..<10]) + [200, 210, 220]
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: scrolledColors)) == true)
        #expect(stitcher.pixelHeight == 13)

        // Scrolling back up over rows that are already captured must not
        // append or prepend duplicates.
        let backUpColors: [UInt8] = Array(baseColors[1..<10]) + [200]
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: backUpColors)) == false)
        #expect(stitcher.pixelHeight == 13)
        let image = try #require(stitcher.makeImage())
        let rows = rowValues(image)
        #expect(rows.count == 13)
        #expect(rows == baseColors + [200, 210, 220])

        // Scrolling up past the original top prepends the newly revealed rows.
        let fresh = try #require(VerticalScrollStitcher(image: frame(width: 8, height: 10, colors: baseColors)))
        let newTopColors: [UInt8] = [5, 15] + Array(baseColors[0..<8])
        #expect(fresh.addFrame(frame(width: 8, height: 10, colors: newTopColors)) == true)
        #expect(fresh.pixelHeight == 12)
        let freshImage = try #require(fresh.makeImage())
        let freshRows = rowValues(freshImage)
        #expect(freshRows.count == 12)
        #expect(Array(freshRows[0..<2]) == [5, 15])
        #expect(Array(freshRows[2..<12]) == baseColors)
    }

    @Test func rejectsDifferentDimensionsAndUnrelatedFrames() throws {
        let baseColors: [UInt8] = Array(0..<10).map { UInt8($0 * 20 + 10) }
        let stitcher = try #require(VerticalScrollStitcher(image: frame(width: 8, height: 10, colors: baseColors)))

        #expect(stitcher.addFrame(frame(width: 9, height: 10, colors: baseColors)) == false)
        #expect(stitcher.addFrame(frame(width: 8, height: 12, colors: Array(repeating: 100, count: 12))) == false)
        // A flat frame with no 10..90-row overlap at any shift must be rejected.
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: Array(repeating: 250, count: 10))) == false)
        #expect(stitcher.pixelHeight == 10)
    }

    @Test func capsHeightAtMaximum() throws {
        let baseColors: [UInt8] = Array(0..<10).map { UInt8($0 * 20 + 10) }
        let stitcher = try #require(
            VerticalScrollStitcher(
                image: frame(width: 8, height: 10, colors: baseColors),
                maxHeight: 15
            )
        )

        let scrolled1 = Array(baseColors[3..<10]) + [200, 210, 220]
        let scrolled2 = Array(scrolled1[3..<10]) + [230, 240, 250]
        let scrolled3 = Array(scrolled2[3..<10]) + [255, 254, 253]
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: scrolled1)) == true)
        #expect(stitcher.pixelHeight == 13)
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: scrolled2)) == true)
        #expect(stitcher.pixelHeight == 15)
        // At the cap, appending more rows is ignored instead of growing.
        #expect(stitcher.addFrame(frame(width: 8, height: 10, colors: scrolled3)) == false)
        #expect(stitcher.pixelHeight == 15)

        // Prepending at the cap trims from the bottom and stays capped.
        let prepending = try #require(
            VerticalScrollStitcher(
                image: frame(width: 8, height: 10, colors: baseColors),
                maxHeight: 15
            )
        )
        let up1 = [1, 2, 3] + Array(baseColors[0..<7])
        #expect(prepending.addFrame(frame(width: 8, height: 10, colors: up1)) == true)
        #expect(prepending.pixelHeight == 13)
        let up2 = [4, 5, 6] + [1, 2, 3] + Array(baseColors[0..<4])
        #expect(prepending.addFrame(frame(width: 8, height: 10, colors: up2)) == true)
        #expect(prepending.pixelHeight == 15)
        let image = try #require(prepending.makeImage())
        let rows = rowValues(image)
        #expect(rows.count == 15)
        #expect(Array(rows[0..<6]) == [4, 5, 6, 1, 2, 3])
        #expect(Array(rows[6..<15]) == Array(baseColors[0..<9]))
    }

    @Test func ignoresLocalizedChangeWithoutScroll() throws {
        let base = [UInt8](repeating: 100, count: 40)
        let stitcher = try #require(VerticalScrollStitcher(image: frame(width: 8, height: 40, colors: base)))

        var changed = base
        for index in 10..<16 { changed[index] = 200 }
        #expect(stitcher.addFrame(frame(width: 8, height: 40, colors: changed)) == false)
        #expect(stitcher.pixelHeight == 40)
    }

    @Test func scrollsDownAndBackUpWithoutDuplicatesOrMissingRows() throws {
        // A 30-row virtual page; each view is 10 rows tall.
        let page: [UInt8] = (0..<30).map { UInt8(12 + $0 * 7) }
        func view(_ offset: Int) -> CGImage {
            frame(width: 8, height: 10, colors: Array(page[offset..<(offset + 10)]))
        }

        let stitcher = try #require(VerticalScrollStitcher(image: view(5)))

        // Scroll down 3 rows: reveals page[15..17].
        #expect(stitcher.addFrame(view(8)) == true)
        #expect(stitcher.pixelHeight == 13)

        // Scroll back up over already-captured rows: no growth.
        #expect(stitcher.addFrame(view(6)) == false)
        #expect(stitcher.pixelHeight == 13)

        // Scroll up past the original top: reveals page[2..4].
        #expect(stitcher.addFrame(view(2)) == true)
        #expect(stitcher.pixelHeight == 16)

        // Scroll down within captured content: no growth.
        #expect(stitcher.addFrame(view(5)) == false)
        #expect(stitcher.pixelHeight == 16)

        // Scroll down past the captured bottom: reveals page[18..19].
        #expect(stitcher.addFrame(view(10)) == true)
        #expect(stitcher.pixelHeight == 18)

        let image = try #require(stitcher.makeImage())
        #expect(rowValues(image) == Array(page[2..<20]))
    }

    @Test func stitchesLargePageDownJumpWithSmallUniqueOverlap() throws {
        // 40-row view, 100-row page; a PageDown-like jump of 32 rows leaves
        // only 8 rows (20%) of overlap.
        let page: [UInt8] = (0..<100).map { UInt8(5 + $0 * 2) }
        func view(_ offset: Int) -> CGImage {
            frame(width: 8, height: 40, colors: Array(page[offset..<(offset + 40)]))
        }

        let stitcher = try #require(VerticalScrollStitcher(image: view(10)))
        #expect(stitcher.addFrame(view(42)) == true)
        #expect(stitcher.pixelHeight == 72)
        let image = try #require(stitcher.makeImage())
        #expect(rowValues(image) == Array(page[10..<82]))
    }

    @Test func ignoresLargePageDownJumpWithNoUsableOverlap() throws {
        // Jump 29 rows on a 30-row view: only 1 row overlaps, which is beyond
        // the 90% maximum shift. The frame must be ignored without corrupting
        // the stitched image.
        let page: [UInt8] = (0..<64).map { UInt8(5 + $0 * 2) }
        func view(_ offset: Int) -> CGImage {
            frame(width: 8, height: 30, colors: Array(page[offset..<(offset + 30)]))
        }

        let stitcher = try #require(VerticalScrollStitcher(image: view(0)))
        #expect(stitcher.addFrame(view(29)) == false)
        #expect(stitcher.pixelHeight == 30)
        let image = try #require(stitcher.makeImage())
        #expect(rowValues(image) == Array(page[0..<30]))
    }

    @Test func ignoresPeriodicContentWithMultipleEqualAlignments() throws {
        let pattern: [UInt8] = [20, 120, 220]
        let initial = (0..<30).map { pattern[$0 % pattern.count] }
        let shifted = (4..<34).map { pattern[$0 % pattern.count] }
        let stitcher = try #require(
            VerticalScrollStitcher(image: frame(width: 8, height: 30, colors: initial))
        )

        #expect(stitcher.addFrame(frame(width: 8, height: 30, colors: shifted)) == false)
        #expect(stitcher.pixelHeight == 30)
        let image = try #require(stitcher.makeImage())
        #expect(rowValues(image) == initial)
    }

    @Test func ignoresIdenticalRowContentWithoutCorruption() throws {
        // Rows with no distinctive content cannot be aligned reliably; a frame
        // with new bottom rows must not be appended at a guessed offset.
        let uniform = [UInt8](repeating: 100, count: 20)
        var withNewRows = uniform
        withNewRows[18] = 120
        withNewRows[19] = 140
        let stitcher = try #require(
            VerticalScrollStitcher(image: frame(width: 8, height: 20, colors: uniform))
        )

        #expect(stitcher.addFrame(frame(width: 8, height: 20, colors: withNewRows)) == false)
        #expect(stitcher.pixelHeight == 20)
        let image = try #require(stitcher.makeImage())
        #expect(rowValues(image) == uniform)
    }
}
