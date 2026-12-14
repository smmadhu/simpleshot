import AppKit

/// Renders a reference sheet of hand-drawn arrows and shapes using the same
/// renderer as the live overlay, so the samples match the app exactly.
enum StyleSheetRenderer {
    static func make(path: String) -> Bool {
        let size = NSSize(width: 1500, height: 1200)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return false }
        rep.size = size

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context

        let canvas = NSRect(origin: .zero, size: size)
        NSGradient(colors: [
            NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 1),
            NSColor(srgbRed: 0.08, green: 0.10, blue: 0.18, alpha: 1)
        ])?.draw(in: canvas, angle: -70)

        let paper = NSColor(srgbRed: 0.97, green: 0.95, blue: 0.90, alpha: 1)
        let ink = NSColor(srgbRed: 0.13, green: 0.15, blue: 0.18, alpha: 1)
        let muted = NSColor(srgbRed: 0.42, green: 0.45, blue: 0.50, alpha: 1)
        let blue = NSColor(srgbRed: 0.16, green: 0.42, blue: 0.95, alpha: 1)
        let red = NSColor(srgbRed: 0.88, green: 0.24, blue: 0.26, alpha: 1)
        let green = NSColor(srgbRed: 0.13, green: 0.60, blue: 0.38, alpha: 1)
        let orange = NSColor(srgbRed: 0.96, green: 0.45, blue: 0.06, alpha: 1)

        // Title
        "Hand-drawn arrows & shapes".draw(
            at: NSPoint(x: 44, y: 1120),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 30, weight: .bold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.95)
            ]
        )
        "Rendered with SimpleShot's real sketch renderer at 2× — pick the roughness and arrowhead that stay legible at screenshot size."
            .draw(
                at: NSPoint(x: 46, y: 1090),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.5)
                ]
            )

        let panel = NSRect(x: 44, y: 48, width: 1412, height: 1000)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 20
        shadow.shadowOffset = NSSize(width: 0, height: -6)
        shadow.set()
        paper.setFill()
        NSBezierPath(roundedRect: panel, xRadius: 18, yRadius: 18).fill()
        NSGraphicsContext.restoreGraphicsState()

        func top(_ offset: CGFloat) -> CGFloat { panel.maxY - offset }

        func text(
            _ string: String,
            x: CGFloat,
            top offset: CGFloat,
            font: NSFont,
            color: NSColor
        ) {
            string.draw(
                at: NSPoint(x: panel.minX + x, y: top(offset) - font.pointSize * 1.28),
                withAttributes: [.font: font, .foregroundColor: color]
            )
        }

        func drawSample(
            _ annotation: Annotation,
            x: CGFloat,
            top offset: CGFloat,
            width: CGFloat,
            height: CGFloat
        ) {
            _ = height
            let cg = context.cgContext
            cg.saveGState()
            cg.translateBy(
                x: panel.minX + x,
                y: panel.maxY - offset
            )
            cg.scaleBy(x: 1, y: -1)
            AnnotationRenderer.draw(annotation)
            cg.restoreGState()
        }

        func arrow(
            _ from: CGPoint,
            _ to: CGPoint,
            bend: CGPoint? = nil,
            color: NSColor,
            width: CGFloat = 4,
            roughness: SketchRoughness,
            head: ArrowheadStyle = .open,
            seed: UInt64
        ) -> Annotation {
            Annotation(
                tool: .arrow,
                points: [from, to],
                color: color,
                lineWidth: width,
                arrowBend: bend,
                sketch: true,
                sketchRoughness: roughness,
                sketchSeed: seed,
                arrowhead: head
            )
        }

        // MARK: Arrows — roughness

        text("ARROWS · ROUGHNESS", x: 40, top: 26,
             font: .systemFont(ofSize: 13, weight: .semibold), color: ink)

        let levels: [(SketchRoughness, String)] = [
            (.light, "Light · single stroke"),
            (.medium, "Medium · double stroke"),
            (.heavy, "Heavy · double stroke")
        ]
        let columnWidth: CGFloat = 430
        let columnGap: CGFloat = 16

        for (index, level) in levels.enumerated() {
            let x = 40 + CGFloat(index) * (columnWidth + columnGap)
            text(level.1, x: x, top: 52,
                 font: .systemFont(ofSize: 10.5, weight: .semibold), color: muted)

            drawSample(
                arrow(
                    CGPoint(x: 18, y: 42),
                    CGPoint(x: columnWidth - 14, y: 42),
                    color: blue,
                    roughness: level.0,
                    seed: 0xA11CE
                ),
                x: x, top: 64, width: columnWidth, height: 80
            )

            drawSample(
                arrow(
                    CGPoint(x: 18, y: 88),
                    CGPoint(x: columnWidth - 14, y: 88),
                    bend: CGPoint(x: columnWidth / 2, y: 34),
                    color: red,
                    roughness: level.0,
                    seed: 0xB0B
                ),
                x: x, top: 148, width: columnWidth, height: 110
            )
        }

        // MARK: Arrowheads

        text("ARROWHEADS · 4 pt · light roughness", x: 40, top: 282,
             font: .systemFont(ofSize: 13, weight: .semibold), color: ink)

        let heads: [(ArrowheadStyle, String)] = [
            (.open, "Open V"),
            (.double, "Double V"),
            (.bar, "Bar"),
            (.dot, "Dot"),
            (.triangle, "Triangle"),
            (.none, "No head")
        ]
        let headWidth: CGFloat = 205
        let headGap: CGFloat = 12

        for (index, head) in heads.enumerated() {
            let x = 40 + CGFloat(index) * (headWidth + headGap)
            drawSample(
                arrow(
                    CGPoint(x: 14, y: 42),
                    CGPoint(x: 168, y: 42),
                    color: blue,
                    roughness: .light,
                    head: head.0,
                    seed: 0xC0FFEE
                ),
                x: x, top: 308, width: headWidth, height: 92
            )
            text(head.1, x: x + 14, top: 366,
                 font: .systemFont(ofSize: 10.5, weight: .medium), color: muted)
        }

        // MARK: Shapes

        text("SHAPES · LIGHT VS MEDIUM", x: 40, top: 418,
             font: .systemFont(ofSize: 13, weight: .semibold), color: ink)

        let shapeNames = ["Rectangle", "Ellipse", "Line", "Marker highlight"]
        let shapeWidth: CGFloat = 285
        let shapeGap: CGFloat = 10
        let shapesX: CGFloat = 136

        for (index, name) in shapeNames.enumerated() {
            text(name, x: shapesX + CGFloat(index) * (shapeWidth + shapeGap), top: 446,
                 font: .systemFont(ofSize: 10.5, weight: .medium), color: muted)
        }

        for (row, level) in [(0, SketchRoughness.light), (1, SketchRoughness.medium)] {
            let rowTop = 468 + CGFloat(row) * 96
            text(level.title, x: 40, top: rowTop + 40,
                 font: .systemFont(ofSize: 11, weight: .semibold), color: ink)

            drawSample(
                Annotation(
                    tool: .rectangle,
                    points: [CGPoint(x: 10, y: 12), CGPoint(x: shapeWidth - 14, y: 78)],
                    color: red,
                    lineWidth: 3.5,
                    sketch: true,
                    sketchRoughness: level,
                    sketchSeed: 0xF00D
                ),
                x: shapesX, top: rowTop, width: shapeWidth, height: 92
            )

            drawSample(
                Annotation(
                    tool: .ellipse,
                    points: [CGPoint(x: 14, y: 16), CGPoint(x: shapeWidth - 18, y: 80)],
                    color: green,
                    lineWidth: 3.5,
                    sketch: true,
                    sketchRoughness: level,
                    sketchSeed: 0xE11E
                ),
                x: shapesX + (shapeWidth + shapeGap), top: rowTop, width: shapeWidth, height: 92
            )

            drawSample(
                Annotation(
                    tool: .line,
                    points: [CGPoint(x: 10, y: 45), CGPoint(x: shapeWidth - 14, y: 45)],
                    color: blue,
                    lineWidth: 3.5,
                    sketch: true,
                    sketchRoughness: level,
                    sketchSeed: 0x1234
                ),
                x: shapesX + 2 * (shapeWidth + shapeGap), top: rowTop, width: shapeWidth, height: 92
            )

            drawSample(
                Annotation(
                    tool: .highlighter,
                    points: [
                        CGPoint(x: 10, y: 48),
                        CGPoint(x: 80, y: 42),
                        CGPoint(x: 150, y: 52),
                        CGPoint(x: 220, y: 44),
                        CGPoint(x: shapeWidth - 14, y: 50)
                    ],
                    color: orange,
                    lineWidth: 20
                ),
                x: shapesX + 3 * (shapeWidth + shapeGap), top: rowTop, width: shapeWidth, height: 92
            )
        }

        // MARK: Widths

        text("STROKE WIDTH · LIGHT ROUGHNESS", x: 40, top: 676,
             font: .systemFont(ofSize: 13, weight: .semibold), color: ink)

        for (index, width) in [CGFloat(2), 3.5, 5, 7].enumerated() {
            let x = shapesX + CGFloat(index) * (shapeWidth + shapeGap)
            drawSample(
                arrow(
                    CGPoint(x: 12, y: 38),
                    CGPoint(x: shapeWidth - 16, y: 38),
                    color: blue,
                    width: width,
                    roughness: .light,
                    seed: 0x55AA
                ),
                x: x, top: 700, width: shapeWidth, height: 72
            )
            text(String(format: "%g pt", width),
                 x: x, top: 768,
                 font: .systemFont(ofSize: 10.5, weight: .medium), color: muted)
        }

        // MARK: Marks

        text("MARKS · PEN TOOL", x: 40, top: 800,
             font: .systemFont(ofSize: 13, weight: .semibold), color: ink)

        let markWidth: CGFloat = 205
        let markGap: CGFloat = 12
        let marksX: CGFloat = 136

        func mark(_ points: [CGPoint], color: NSColor, width: CGFloat) -> Annotation {
            Annotation(
                tool: .pen,
                points: points,
                color: color,
                lineWidth: width
            )
        }

        var circlePoints: [CGPoint] = []
        for index in 0...30 {
            let t = CGFloat(index) / 30 * .pi * 2
            let wobble = index == 0 || index == 30
                ? 0
                : sin(t * 3 + 0.8) * 2.4
            circlePoints.append(
                CGPoint(
                    x: 84 + cos(t) * (56 + wobble),
                    y: 42 + sin(t) * (30 + wobble)
                )
            )
        }

        let marks: [(String, [([CGPoint], NSColor)])] = [
            ("Check", [([CGPoint(x: 22, y: 52), CGPoint(x: 56, y: 72), CGPoint(x: 132, y: 12)], green)]),
            ("Cross", [
                ([CGPoint(x: 46, y: 14), CGPoint(x: 128, y: 68)], red),
                ([CGPoint(x: 128, y: 14), CGPoint(x: 46, y: 68)], red)
            ]),
            ("Circle", [(circlePoints, blue)])
        ]

        for (index, entry) in marks.enumerated() {
            let x = marksX + CGFloat(index) * (markWidth + markGap)
            for stroke in entry.1 {
                drawSample(
                    mark(stroke.0, color: stroke.1, width: 5),
                    x: x, top: 822, width: markWidth, height: 84
                )
            }
            text(entry.0, x: x + 12, top: 912,
                 font: .systemFont(ofSize: 10.5, weight: .medium), color: muted)
        }

        text("Light single-stroke is the cleanest readable option; double stroke feels more hand-drawn but gets busy at small sizes.",
             x: 40, top: 944,
             font: .systemFont(ofSize: 10.5, weight: .medium), color: muted)

        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: URL(fileURLWithPath: path))
            return true
        } catch {
            return false
        }
    }
}
