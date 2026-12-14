import AppKit

enum DemoImage {
    /// A synthetic desktop used for `--demo-overlay` and the export self-test,
    /// so the UI can be previewed without Screen Recording permission.
    static func desktop(size: CGSize, scale: CGFloat) -> CGImage? {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        guard width > 0, height > 0 else { return nil }

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }

        rep.size = size

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        drawDesktop(size: size)
        NSGraphicsContext.restoreGraphicsState()

        return rep.cgImage
    }

    static func drawDesktop(size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)

        let gradient = NSGradient(colors: [
            NSColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 1),
            NSColor(srgbRed: 0.10, green: 0.16, blue: 0.27, alpha: 1),
            NSColor(srgbRed: 0.16, green: 0.12, blue: 0.24, alpha: 1)
        ])
        gradient?.draw(in: bounds, angle: -35)

        // Soft glow
        if let glow = NSGradient(colors: [
            NSColor(srgbRed: 0.20, green: 0.45, blue: 0.95, alpha: 0.20),
            NSColor.clear
        ]) {
            glow.draw(
                in: CGRect(
                    x: size.width * 0.45,
                    y: size.height * 0.35,
                    width: size.width * 0.6,
                    height: size.height * 0.65
                ),
                relativeCenterPosition: .zero
            )
        }

        // Menu bar
        NSColor.white.withAlphaComponent(0.05).setFill()
        NSBezierPath(rect: CGRect(x: 0, y: size.height - 26, width: size.width, height: 26)).fill()

        // Fake app window
        let windowRect = CGRect(
            x: size.width * 0.13,
            y: size.height * 0.17,
            width: size.width * 0.62,
            height: size.height * 0.62
        )
        NSColor(calibratedWhite: 0.09, alpha: 0.97).setFill()
        NSBezierPath(roundedRect: windowRect, xRadius: 12, yRadius: 12).fill()

        let titleBar = CGRect(
            x: windowRect.minX,
            y: windowRect.maxY - 42,
            width: windowRect.width,
            height: 42
        )
        NSColor(calibratedWhite: 0.14, alpha: 1).setFill()
        NSBezierPath(
            roundedRect: titleBar,
            xRadius: 12,
            yRadius: 12
        ).fill()

        let colors: [NSColor] = [
            NSColor(srgbRed: 1, green: 0.37, blue: 0.34, alpha: 1),
            NSColor(srgbRed: 1, green: 0.74, blue: 0.18, alpha: 1),
            NSColor(srgbRed: 0.25, green: 0.80, blue: 0.35, alpha: 1)
        ]
        for (index, color) in colors.enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: CGRect(
                x: titleBar.minX + 16 + CGFloat(index) * 18,
                y: titleBar.midY - 5,
                width: 10,
                height: 10
            )).fill()
        }

        let title = "SimpleShot — Design Preview"
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.75)
        ]
        let titleSize = title.size(withAttributes: titleAttributes)
        title.draw(
            at: CGPoint(
                x: titleBar.midX - titleSize.width / 2,
                y: titleBar.midY - titleSize.height / 2
            ),
            withAttributes: titleAttributes
        )

        // Muted content blocks
        let blockColors: [NSColor] = [
            NSColor(srgbRed: 0.24, green: 0.45, blue: 0.85, alpha: 0.55),
            NSColor(srgbRed: 0.30, green: 0.66, blue: 0.62, alpha: 0.45),
            NSColor(srgbRed: 0.72, green: 0.40, blue: 0.72, alpha: 0.40)
        ]
        for (index, color) in blockColors.enumerated() {
            color.setFill()
            let block = CGRect(
                x: windowRect.minX + 34,
                y: windowRect.maxY - 130 - CGFloat(index) * 92,
                width: windowRect.width - 68,
                height: 62
            )
            NSBezierPath(roundedRect: block, xRadius: 8, yRadius: 8).fill()
        }

        let body = """
        A fast, quiet screenshot tool.
        Hotkey  ·  drag  ·  annotate  ·  Enter
        """
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.45)
        ]
        body.draw(
            at: CGPoint(x: windowRect.minX + 34, y: windowRect.minY + 34),
            withAttributes: bodyAttributes
        )

        // A second window peeking in from the right
        let sideRect = CGRect(
            x: size.width * 0.79,
            y: size.height * 0.26,
            width: size.width * 0.17,
            height: size.height * 0.42
        )
        NSColor(calibratedWhite: 0.13, alpha: 0.95).setFill()
        NSBezierPath(roundedRect: sideRect, xRadius: 10, yRadius: 10).fill()
        NSColor(srgbRed: 0.20, green: 0.48, blue: 0.95, alpha: 0.55).setFill()
        NSBezierPath(
            roundedRect: sideRect.insetBy(dx: 14, dy: 16),
            xRadius: 6,
            yRadius: 6
        ).fill()

        // Dock hint
        let dock = CGRect(
            x: size.width * 0.3,
            y: 12,
            width: size.width * 0.4,
            height: 44
        )
        NSColor.white.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: dock, xRadius: 12, yRadius: 12).fill()
        for index in 0..<6 {
            NSColor.white.withAlphaComponent(0.16 + Double(index) * 0.03).setFill()
            NSBezierPath(roundedRect: CGRect(
                x: dock.minX + 20 + CGFloat(index) * 34,
                y: dock.minY + 9,
                width: 26,
                height: 26
            ), xRadius: 6, yRadius: 6).fill()
        }
    }
}
