import AppKit

enum TextImageRenderer {
    /// Rasterizes text into a transparent raster image. Building it as a
    /// CGImage-backed NSImage keeps it upright in both the live overlay and
    /// the exported bitmap, and lets the annotation renderer rotate it.
    static func makeImage(
        text: String,
        fontSize: CGFloat,
        color: NSColor,
        size: CGSize,
        padding: NSSize,
        fontName: String? = nil
    ) -> NSImage? {
        guard !text.isEmpty, size.width > 1, size.height > 1 else { return nil }

        let scale: CGFloat = 2
        let pixelWidth = max(1, Int(size.width * scale))
        let pixelHeight = max(1, Int(size.height * scale))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }

        rep.size = NSSize(width: pixelWidth, height: pixelHeight)

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context

        let font = fontName.flatMap { NSFont(name: $0, size: fontSize * scale) }
            ?? NSFont.systemFont(ofSize: fontSize * scale, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraphStyle()
        ]
        let textRect = NSRect(
            x: padding.width * scale,
            y: padding.height * scale,
            width: max(1, (size.width - padding.width * 2) * scale),
            height: max(1, (size.height - padding.height * 2) * scale)
        )
        (text as NSString).draw(in: textRect, withAttributes: attributes)

        NSGraphicsContext.restoreGraphicsState()

        guard let cgImage = rep.cgImage else { return nil }
        return NSImage(cgImage: cgImage, size: size)
    }

    private static func paragraphStyle() -> NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment = .left
        return paragraph
    }
}
