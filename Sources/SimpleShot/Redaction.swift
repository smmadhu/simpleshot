import AppKit
import CoreImage

enum RedactionRenderer {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders the blurred/pixelated content for a redaction rectangle.
    /// Coordinates are in selection-local points; the output image is at
    /// native pixel density and is drawn back into the rectangle.
    static func makeImage(
        captured: CGImage,
        scale: CGFloat,
        selection: CGRect,
        localRect: CGRect,
        style: RedactionStyle
    ) -> NSImage? {
        guard style != .solid else { return nil }

        let global = CGRect(
            x: (selection.minX + localRect.minX) * scale,
            y: (selection.minY + localRect.minY) * scale,
            width: localRect.width * scale,
            height: localRect.height * scale
        ).integral
        let imageBounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(captured.width),
            height: CGFloat(captured.height)
        )
        let region = global.intersection(imageBounds)
        guard region.width >= 2, region.height >= 2 else { return nil }

        switch style {
        case .blur:
            return blurred(captured: captured, region: region, scale: scale)
        case .pixelate:
            return pixelated(captured: captured, region: region, scale: scale)
        case .solid:
            return nil
        }
    }

    private static func pixelated(captured: CGImage, region: CGRect, scale: CGFloat) -> NSImage? {
        guard let crop = captured.cropping(to: region) else { return nil }
        let input = CIImage(cgImage: crop)
        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(max(6.0, 12.0 * scale), forKey: kCIInputScaleKey)
        filter.setValue(
            CIVector(x: input.extent.midX, y: input.extent.midY),
            forKey: kCIInputCenterKey
        )
        guard let output = filter.outputImage?.cropped(to: input.extent),
              let cgImage = context.createCGImage(output, from: input.extent) else {
            return nil
        }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }

    private static func blurred(captured: CGImage, region: CGRect, scale: CGFloat) -> NSImage? {
        let radius = max(8.0, 14.0 * scale)
        let padding = Int(ceil(radius * 2))
        let imageBounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(captured.width),
            height: CGFloat(captured.height)
        )
        let padded = region
            .insetBy(dx: -CGFloat(padding), dy: -CGFloat(padding))
            .intersection(imageBounds)

        guard let crop = captured.cropping(to: padded) else { return nil }
        let input = CIImage(cgImage: crop)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage else { return nil }

        // CIImage coordinates are bottom-left based; our region is top-left.
        let top = region.minY - padded.minY
        let left = region.minX - padded.minX
        let ciRect = CGRect(
            x: left,
            y: padded.height - top - region.height,
            width: region.width,
            height: region.height
        )
        let cropped = output.cropped(to: ciRect)
        guard let cgImage = context.createCGImage(cropped, from: ciRect) else {
            return nil
        }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }
}
