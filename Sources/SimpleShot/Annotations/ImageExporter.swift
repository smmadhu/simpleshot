import AppKit

enum ImageExporter {
    /// Combines the frozen screen capture, the selected rectangle and the
    /// annotations into a single image at the display's native pixel density.
    static func render(
        captured: CGImage,
        scale: CGFloat,
        selection: CGRect,
        annotations: [Annotation]
    ) -> NSImage? {
        let pixelWidth = Int((selection.width * scale).rounded())
        let pixelHeight = Int((selection.height * scale).rounded())
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        let cropRect = CGRect(
            x: (selection.minX * scale).rounded(),
            y: (selection.minY * scale).rounded(),
            width: CGFloat(pixelWidth),
            height: CGFloat(pixelHeight)
        ).integral

        guard let cropped = captured.cropping(to: cropRect) else { return nil }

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
        context.imageInterpolation = .high

        let image = NSImage(
            cgImage: cropped,
            size: NSSize(width: pixelWidth, height: pixelHeight)
        )
        image.draw(in: NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        // Flip so annotation coordinates (top-left origin) map correctly,
        // and scale points to native pixels.
        context.cgContext.saveGState()
        context.cgContext.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.cgContext.scaleBy(x: scale, y: -scale)
        let redactionContext = RedactionRenderContext(
            captured: captured,
            scale: scale,
            selection: selection
        )
        for annotation in annotations {
            AnnotationRenderer.draw(annotation, redactionContext: redactionContext)
        }
        context.cgContext.restoreGState()

        NSGraphicsContext.restoreGraphicsState()

        let result = NSImage(size: NSSize(width: pixelWidth, height: pixelHeight))
        result.addRepresentation(rep)
        return result
    }

    static func pngData(from image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    static func copyToPasteboard(_ image: NSImage) {
        let tiff = image.tiffRepresentation
        let png = tiff.flatMap(NSBitmapImageRep.init(data:))?
            .representation(using: .png, properties: [:])

        var types: [NSPasteboard.PasteboardType] = []
        if png != nil { types.append(.png) }
        if tiff != nil { types.append(.tiff) }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareTypes(types, owner: nil)
        if let png { pasteboard.setData(png, forType: .png) }
        if let tiff { pasteboard.setData(tiff, forType: .tiff) }
    }
}
