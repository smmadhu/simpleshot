import AppKit
import CoreImage
import Foundation
import Testing
@testable import SimpleShotKit

@Suite("TextRecognizer")
struct TextRecognizerTests {
    @Test func recognizesDrawnText() throws {
        let size = NSSize(width: 420, height: 140)
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        rep.size = size
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        ("Hello OCR 123" as NSString).draw(
            at: NSPoint(x: 28, y: 48),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 48, weight: .semibold),
                .foregroundColor: NSColor.black
            ]
        )
        NSGraphicsContext.restoreGraphicsState()
        let image = try #require(rep.cgImage)

        let recognized = TextRecognizer.recognizeText(in: image)
        #expect(recognized.localizedCaseInsensitiveContains("hello"))
        #expect(recognized.contains("123"))
    }

    @Test func blankImageReturnsEmptyText() throws {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 120,
            pixelsHigh: 80,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let image = try #require(rep.cgImage)
        #expect(TextRecognizer.recognizeText(in: image).isEmpty)
    }

    @Test func lineBreakFormattingAndPreview() {
        let result = TextRecognitionResult(
            textLines: ["Invoice #42", "  Total   due: $12  ", "Invoice #42"],
            codes: ["https://example.com/42"]
        )
        #expect(result.lineCount == 3)
        #expect(result.formattedText(keepLineBreaks: true) == "Invoice #42\nTotal due: $12\nhttps://example.com/42")
        #expect(result.formattedText(keepLineBreaks: false) == "Invoice #42 Total due: $12 https://example.com/42")
        #expect(result.previewText(maxLength: 10) == "Invoice #4…")
        #expect(TextRecognitionResult(textLines: [], codes: ["https://x"]).previewText() == "https://x")
        #expect(
            result.copyToastMessage(keepLineBreaks: true)
                == "Copied 3 lines incl. code: “Invoice #42”"
        )
        #expect(
            result.copyToastMessage(keepLineBreaks: false)
                == "Copied 3 lines incl. code (joined): “Invoice #42”"
        )
        let textOnly = TextRecognitionResult(
            textLines: ["Invoice #42", "Total due: $12", "Thank you"]
        )
        #expect(
            textOnly.copyToastMessage(keepLineBreaks: true)
                == "Copied 3 lines: “Invoice #42”"
        )
        #expect(
            textOnly.copyToastMessage(keepLineBreaks: false)
                == "Copied 3 lines (joined): “Invoice #42”"
        )
        let codeOnly = TextRecognitionResult(textLines: [], codes: ["https://example.com/42"])
        #expect(codeOnly.copyToastMessage(keepLineBreaks: true) == "Copied code: “https://example.com/42”")

        let multipleCodes = TextRecognitionResult(
            textLines: [],
            codes: ["https://example.com/42", "INV-2026-0042"]
        )
        #expect(
            multipleCodes.copyToastMessage(keepLineBreaks: true)
                == "Copied 2 codes: “https://example.com/42”"
        )
        #expect(
            multipleCodes.copyToastMessage(keepLineBreaks: false)
                == "Copied 2 codes (joined): “https://example.com/42”"
        )

        // A code payload that duplicates a recognized text line is deduplicated
        // and reported as a single line, not as an extra code.
        let duplicateCode = TextRecognitionResult(
            textLines: ["https://example.com/42"],
            codes: ["https://example.com/42"]
        )
        #expect(duplicateCode.lineCount == 1)
        #expect(
            duplicateCode.copyToastMessage(keepLineBreaks: true)
                == "Copied 1 line: “https://example.com/42”"
        )

        // Whitespace-only OCR lines are ignored when deciding whether the
        // result is code-only.
        let blankTextWithCode = TextRecognitionResult(textLines: ["   "], codes: ["INV-2026-0042"])
        #expect(
            blankTextWithCode.copyToastMessage(keepLineBreaks: true)
                == "Copied code: “INV-2026-0042”"
        )
    }

    @Test func clipboardTextJoinsOrKeepsLines() {
        let result = TextRecognitionResult(
            textLines: ["Line one", "Line two"],
            codes: ["CODE-42"]
        )
        #expect(result.formattedText(keepLineBreaks: true) == "Line one\nLine two\nCODE-42")
        #expect(result.formattedText(keepLineBreaks: false) == "Line one Line two CODE-42")
    }

    @Test func previewTruncatesLongLine() {
        let long = String(repeating: "A", count: 60)
        let result = TextRecognitionResult(textLines: [long])
        #expect(result.previewText(maxLength: 10) == "AAAAAAAAAA…")
        #expect(result.previewText() == String(repeating: "A", count: 36) + "…")
        #expect(
            result.copyToastMessage(keepLineBreaks: true, maxPreviewLength: 12)
                == "Copied 1 line: “AAAAAAAAAAAA…”"
        )
        let exact = TextRecognitionResult(textLines: [String(repeating: "B", count: 10)])
        #expect(exact.previewText(maxLength: 10) == "BBBBBBBBBB")
    }

    @Test func preservesBarcodePayloadWhitespace() {
        let payload = "https://example.com/a\nLine2\tTabbed   spaced"
        let result = TextRecognitionResult(
            textLines: [],
            codes: ["  \n\(payload)\n  "]
        )
        #expect(result.lineCount == 1)
        #expect(!result.isEmpty)
        #expect(result.allLines == [payload])
        #expect(result.formattedText(keepLineBreaks: true) == payload)
        #expect(result.formattedText(keepLineBreaks: false) == payload)
        #expect(result.previewText(maxLength: 100) == payload)
        #expect(result.copyToastMessage(keepLineBreaks: true, maxPreviewLength: payload.count) == "Copied code: “\(payload)”")
        #expect(result.copyToastMessage(keepLineBreaks: false, maxPreviewLength: payload.count) == "Copied code: “\(payload)”")
        let preview = result.previewText(maxLength: 30)
        #expect(result.previewText() == result.previewText(maxLength: 36))
        #expect(result.copyToastMessage(keepLineBreaks: true) == "Copied code: “\(preview)”")

        // Duplicate codes differing only in surrounding whitespace dedupe.
        let duplicates = TextRecognitionResult(
            textLines: [],
            codes: ["  A\nB  ", "A\nB", "\tA\nB\n"]
        )
        #expect(duplicates.lineCount == 1)
        #expect(duplicates.formattedText(keepLineBreaks: true) == "A\nB")
        #expect(duplicates.copyToastMessage(keepLineBreaks: false) == "Copied code: “A\nB”")
    }

    @Test func dedupesTextAndCodeAfterNormalization() {
        let collapsed = TextRecognitionResult(
            textLines: ["  Hello    World  "],
            codes: ["  Hello World  "]
        )
        #expect(collapsed.lineCount == 1)
        #expect(collapsed.allLines == ["Hello World"])
        #expect(collapsed.formattedText(keepLineBreaks: true) == "Hello World")
        #expect(collapsed.formattedText(keepLineBreaks: false) == "Hello World")
        #expect(collapsed.previewText() == "Hello World")
        #expect(collapsed.copyToastMessage(keepLineBreaks: true) == "Copied 1 line: “Hello World”")

        // A text line with a newline normalizes to the same line as the code.
        let newlineText = TextRecognitionResult(
            textLines: ["Line1\nLine2"],
            codes: ["Line1 Line2"]
        )
        #expect(newlineText.lineCount == 1)
        #expect(newlineText.formattedText(keepLineBreaks: true) == "Line1 Line2")
        #expect(newlineText.copyToastMessage(keepLineBreaks: false) == "Copied 1 line: “Line1 Line2”")

        // A code payload with internal double spaces is preserved verbatim, so
        // it is a distinct output line from the single-spaced text line.
        let preserved = TextRecognitionResult(
            textLines: ["Hello World"],
            codes: ["Hello  World"]
        )
        #expect(preserved.lineCount == 2)
        #expect(preserved.formattedText(keepLineBreaks: true) == "Hello World\nHello  World")
        #expect(preserved.formattedText(keepLineBreaks: false) == "Hello World Hello  World")
        #expect(
            preserved.copyToastMessage(keepLineBreaks: true)
                == "Copied 2 lines incl. code: “Hello World”"
        )
        #expect(
            preserved.copyToastMessage(keepLineBreaks: false)
                == "Copied 2 lines incl. code (joined): “Hello World”"
        )
    }

    @Test func mixedTextAndCodeSummaryStaysConsistent() {
        let result = TextRecognitionResult(
            textLines: ["  First   line  ", "First line"],
            codes: ["Code\nLine  2", "Code\nLine  2", "First line"]
        )
        #expect(result.lineCount == 2)
        #expect(result.allLines == ["First line", "Code\nLine  2"])
        #expect(result.formattedText(keepLineBreaks: true) == "First line\nCode\nLine  2")
        #expect(result.formattedText(keepLineBreaks: false) == "First line Code\nLine  2")
        #expect(result.previewText() == "First line")
        #expect(
            result.copyToastMessage(keepLineBreaks: true)
                == "Copied 2 lines incl. code: “First line”"
        )
        #expect(
            result.copyToastMessage(keepLineBreaks: false)
                == "Copied 2 lines incl. code (joined): “First line”"
        )
    }

    @Test func recognizesTextAndQRCodeTogether() throws {
        let size = NSSize(width: 460, height: 260)
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        rep.size = size
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        let qr = try makeCodeImage(
            filterName: "CIQRCodeGenerator",
            message: "https://example.com/mixed"
        )
        NSImage(cgImage: qr, size: NSSize(width: qr.width, height: qr.height))
            .draw(in: NSRect(x: 300, y: 20, width: 140, height: 140))
        ("Mixed OCR 789" as NSString).draw(
            at: NSPoint(x: 20, y: 110),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 34, weight: .semibold),
                .foregroundColor: NSColor.black
            ]
        )
        NSGraphicsContext.restoreGraphicsState()
        let image = try #require(rep.cgImage)

        let result = TextRecognizer.recognize(in: image)
        #expect(result.textLines.contains { $0.localizedCaseInsensitiveContains("mixed") })
        #expect(result.codes.contains("https://example.com/mixed"))
        let formatted = result.formattedText(keepLineBreaks: true)
        #expect(formatted.contains("https://example.com/mixed"))
    }

    @Test func detectsQRCodePayload() throws {
        let image = try makeCodeImage(
            filterName: "CIQRCodeGenerator",
            message: "https://example.com/invoice/42"
        )
        let result = TextRecognizer.recognize(in: image)
        #expect(result.codes.contains("https://example.com/invoice/42"))
    }

    @Test func detectsBarcodePayload() throws {
        let image = try makeCodeImage(
            filterName: "CICode128BarcodeGenerator",
            message: "INV-2026-0042"
        )
        let result = TextRecognizer.recognize(in: image)
        #expect(result.codes.contains("INV-2026-0042"))
    }

    @Test func recognitionScaleLimitsHugeAndTinyImages() {
        #expect(TextRecognizer.recognitionScale(width: 1200, height: 800) == 1)
        #expect(TextRecognizer.recognitionScale(width: 6000, height: 3000) == 0.5)
        #expect(TextRecognizer.recognitionScale(width: 400, height: 32) == 2)
        #expect(TextRecognizer.recognitionScale(width: 60, height: 8) == 4)
        // Upscaling never pushes the long side past the cap.
        #expect(TextRecognizer.recognitionScale(width: 2900, height: 20) * 2900 <= 3000)
        #expect(TextRecognizer.recognitionScale(width: 0, height: 10) == 1)
    }

    @Test func preparedImageHonorsScale() throws {
        let image = try makeCodeImage(filterName: "CIQRCodeGenerator", message: "x")
        let small = try #require(image.cropping(to: CGRect(x: 0, y: 0, width: 100, height: 20)))
        let prepared = TextRecognizer.preparedForRecognition(small)
        #expect(prepared.width == 320)
        #expect(prepared.height == 64)
    }

    @Test func recognitionLanguagesAreFixed() {
        #expect(!TextRecognizer.recognitionLanguages.isEmpty)
        #expect(TextRecognizer.recognitionLanguages.contains { $0.hasPrefix("en") })
    }

    @Test func cancelledJobThrowsCancellation() throws {
        let image = try makeCodeImage(filterName: "CIQRCodeGenerator", message: "cancel")
        let job = TextRecognitionJob()
        job.cancel()
        #expect(throws: CancellationError.self) {
            try TextRecognizer.recognize(in: image, job: job)
        }
    }

    private func makeCodeImage(filterName: String, message: String) throws -> CGImage {
        let filter = try #require(CIFilter(name: filterName))
        filter.setValue(message.data(using: .utf8), forKey: "inputMessage")
        if filterName == "CIQRCodeGenerator" {
            filter.setValue("M", forKey: "inputCorrectionLevel")
        }
        let output = try #require(filter.outputImage)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let white = CIImage(color: CIColor.white).cropped(to: scaled.extent)
        let composited = scaled.composited(over: white)
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return try #require(context.createCGImage(composited, from: composited.extent))
    }
}
