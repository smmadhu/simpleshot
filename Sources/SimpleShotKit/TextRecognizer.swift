import CoreGraphics
import CoreText
import Foundation
import Vision

/// Text and barcode payloads recognized from one image.
public struct TextRecognitionResult: Equatable, Sendable {
    public let textLines: [String]
    public let codes: [String]

    public init(textLines: [String], codes: [String] = []) {
        self.textLines = textLines
        self.codes = codes
    }

    private struct Entry {
        let value: String
        let isCode: Bool
    }

    /// Normalized text lines followed by trimmed barcode/QR payloads, deduped
    /// after normalization. Text lines have internal whitespace collapsed;
    /// barcode payloads keep their internal whitespace/newlines verbatim.
    private var normalizedEntries: [Entry] {
        var seen = Set<String>()
        var entries: [Entry] = []
        for raw in textLines {
            let value = Self.collapseWhitespace(raw)
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            entries.append(Entry(value: value, isCode: false))
        }
        for raw in codes {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            entries.append(Entry(value: value, isCode: true))
        }
        return entries
    }

    /// Unique non-empty text lines followed by unique barcode/QR payloads.
    public var allLines: [String] {
        normalizedEntries.map(\.value)
    }

    public var lineCount: Int { normalizedEntries.count }
    public var isEmpty: Bool { normalizedEntries.isEmpty }

    public func formattedText(keepLineBreaks: Bool) -> String {
        normalizedEntries
            .map(\.value)
            .joined(separator: keepLineBreaks ? "\n" : " ")
    }

    public func previewText(maxLength: Int = 36) -> String {
        Self.preview(normalizedEntries.first?.value, maxLength: maxLength)
    }

    /// Short toast preview shown after copying OCR/barcode output.
    public func copyToastMessage(
        keepLineBreaks: Bool,
        maxPreviewLength: Int = 30
    ) -> String {
        let entries = normalizedEntries
        let count = entries.count
        let hasText = entries.contains { !$0.isCode }
        let hasCodes = entries.contains { $0.isCode }
        let preview = Self.preview(entries.first?.value, maxLength: maxPreviewLength)
        let joined = !keepLineBreaks && count > 1 ? " (joined)" : ""

        // Codes only (either no OCR text, or only whitespace OCR text).
        if hasCodes, !hasText {
            return count == 1
                ? "Copied code: “\(preview)”"
                : "Copied \(count) codes\(joined): “\(preview)”"
        }

        let lines = "\(count) line\(count == 1 ? "" : "s")"
        if hasCodes {
            return "Copied \(lines) incl. code\(joined): “\(preview)”"
        }
        return "Copied \(lines)\(joined): “\(preview)”"
    }

    private static func preview(_ value: String?, maxLength: Int) -> String {
        guard let value, !value.isEmpty else { return "" }
        let limit = max(0, maxLength)
        guard value.count > limit else { return value }
        return String(value.prefix(limit)) + "…"
    }

    private static func collapseWhitespace(_ text: String) -> String {
        text.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A handle for one in-flight recognition. Cancelling it stops the Vision
/// requests instead of letting a stale read keep using the CPU.
public final class TextRecognitionJob: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [VNRequest] = []
    private var cancelled = false

    public init() {}

    public var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    public func cancel() {
        let pending: [VNRequest] = lock.withLock {
            cancelled = true
            return requests
        }
        pending.forEach { $0.cancel() }
    }

    /// Returns false when the job was cancelled before the requests started.
    fileprivate func register(_ newRequests: [VNRequest]) -> Bool {
        lock.withLock {
            guard !cancelled else { return false }
            requests = newRequests
            return true
        }
    }
}

/// On-device OCR and barcode recognition for the palette's OCR action.
public enum TextRecognizer {
    /// Images whose longer side is above this are scaled down before reading.
    static let maxLongSide: CGFloat = 3000
    /// Images whose shorter side is below this are scaled up before reading.
    static let minShortSide: CGFloat = 64
    static let maxUpscale: CGFloat = 4

    /// Fixed recognition languages from the user's preferred languages, plus
    /// English. Detecting the language on every read is slow and unreliable
    /// on short snippets.
    static let recognitionLanguages: [String] = {
        let probe = VNRecognizeTextRequest()
        probe.recognitionLevel = .accurate
        let supported = (try? probe.supportedRecognitionLanguages()) ?? []
        var languages: [String] = []
        func add(_ language: String) {
            if !languages.contains(language) { languages.append(language) }
        }
        for preferred in Locale.preferredLanguages {
            if supported.contains(preferred) {
                add(preferred)
                continue
            }
            let code = preferred.split(separator: "-").first.map(String.init) ?? preferred
            if let match = supported.first(where: {
                $0 == code || $0.hasPrefix(code + "-")
            }) {
                add(match)
            }
        }
        if !languages.contains(where: { $0.hasPrefix("en") }) {
            add("en-US")
        }
        return languages
    }()

    /// Reads text and codes, returning an empty result if Vision fails.
    public static func recognize(in image: CGImage) -> TextRecognitionResult {
        (try? recognize(in: image, job: nil)) ?? TextRecognitionResult(textLines: [])
    }

    /// Reads text and codes. Throws `CancellationError` when `job` is
    /// cancelled, or the Vision error when recognition fails.
    public static func recognize(
        in image: CGImage,
        job: TextRecognitionJob?
    ) throws -> TextRecognitionResult {
        let image = preparedForRecognition(image)

        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .accurate
        textRequest.usesLanguageCorrection = true
        textRequest.automaticallyDetectsLanguage = false
        textRequest.recognitionLanguages = recognitionLanguages

        let barcodeRequest = VNDetectBarcodesRequest()

        if let job, !job.register([textRequest, barcodeRequest]) {
            throw CancellationError()
        }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([textRequest, barcodeRequest])
        } catch {
            if job?.isCancelled == true { throw CancellationError() }
            throw error
        }
        if job?.isCancelled == true { throw CancellationError() }

        let textObservations = (textRequest.results ?? []).sorted { lhs, rhs in
            let lhsMidY = lhs.boundingBox.midY
            let rhsMidY = rhs.boundingBox.midY
            if abs(lhsMidY - rhsMidY) > 0.02 {
                return lhsMidY > rhsMidY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }
        let textLines = textObservations
            .compactMap { $0.topCandidates(1).first?.string }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let barcodeObservations = (barcodeRequest.results ?? []).sorted { lhs, rhs in
            let lhsMidY = lhs.boundingBox.midY
            let rhsMidY = rhs.boundingBox.midY
            if abs(lhsMidY - rhsMidY) > 0.02 {
                return lhsMidY > rhsMidY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }
        let codes = barcodeObservations
            .compactMap { $0.payloadStringValue }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return TextRecognitionResult(textLines: textLines, codes: codes)
    }

    /// Convenience wrapper returning newline-separated text and code payloads.
    public static func recognizeText(in image: CGImage) -> String {
        recognize(in: image).formattedText(keepLineBreaks: true)
    }

    /// Loads the Vision text models in the background so the first real read
    /// is not slowed down by model loading. Safe to call repeatedly.
    public static func warmUp() {
        DispatchQueue.global(qos: .utility).async {
            _ = warmedUp
        }
    }

    private static let warmedUp: Bool = {
        guard let image = makeWarmUpImage() else { return false }
        _ = recognize(in: image)
        return true
    }()

    /// The scale applied before recognition: down for huge images, up for
    /// tiny ones, 1 otherwise.
    static func recognitionScale(width: Int, height: Int) -> CGFloat {
        let longSide = CGFloat(max(width, height))
        let shortSide = CGFloat(min(width, height))
        guard longSide > 0, shortSide > 0 else { return 1 }
        if longSide > maxLongSide {
            return maxLongSide / longSide
        }
        if shortSide < minShortSide {
            // Never let upscaling push the long side past the cap.
            return min(maxUpscale, minShortSide / shortSide, maxLongSide / longSide)
        }
        return 1
    }

    static func preparedForRecognition(_ image: CGImage) -> CGImage {
        let scale = recognitionScale(width: image.width, height: image.height)
        guard abs(scale - 1) > 0.01 else { return image }
        let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    private static func makeWarmUpImage() -> CGImage? {
        let width = 240
        let height = 64
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 32, nil)
        let attributes = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        ] as CFDictionary
        guard let text = CFAttributedStringCreate(nil, "Warm up" as CFString, attributes) else {
            return nil
        }
        let line = CTLineCreateWithAttributedString(text)
        context.textPosition = CGPoint(x: 12, y: 20)
        CTLineDraw(line, context)
        return context.makeImage()
    }
}
