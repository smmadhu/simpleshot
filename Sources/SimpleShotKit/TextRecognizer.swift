import CoreGraphics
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

/// On-device OCR and barcode recognition for the palette's OCR action.
public enum TextRecognizer {
    public static func recognize(in image: CGImage) -> TextRecognitionResult {
        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .accurate
        textRequest.usesLanguageCorrection = true
        textRequest.automaticallyDetectsLanguage = true

        let barcodeRequest = VNDetectBarcodesRequest()

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([textRequest, barcodeRequest])
        } catch {
            return TextRecognitionResult(textLines: [], codes: [])
        }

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
}
