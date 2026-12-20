import AppKit

struct RedactionRenderContext {
    let captured: CGImage
    let scale: CGFloat
    let selection: CGRect
}

enum AnnotationRenderer {
    static func draw(_ annotation: Annotation, redactionContext: RedactionRenderContext? = nil) {
        guard let first = annotation.points.first else { return }
        let color = annotation.color
        color.setStroke()
        color.setFill()

        switch annotation.tool {
        case .select:
            break

        case .line, .arrow:
            guard annotation.points.count >= 2, let last = annotation.points.last else { return }
            if annotation.sketch {
                drawSketchArrow(annotation, from: first, to: last)
                break
            }
            let control = quadraticControl(
                start: first,
                end: last,
                bend: annotation.arrowBend
            )

            let path = NSBezierPath()
            path.lineWidth = annotation.lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            apply(annotation.strokeStyle, to: path, lineWidth: annotation.lineWidth)

            if let control {
                // Quadratic curve through the bend point, expressed as a cubic.
                let c1 = CGPoint(
                    x: first.x + (control.x - first.x) * 2 / 3,
                    y: first.y + (control.y - first.y) * 2 / 3
                )
                let c2 = CGPoint(
                    x: last.x + (control.x - last.x) * 2 / 3,
                    y: last.y + (control.y - last.y) * 2 / 3
                )
                path.move(to: first)
                path.curve(to: last, controlPoint1: c1, controlPoint2: c2)
            } else {
                path.move(to: first)
                path.line(to: last)
            }
            path.stroke()

            if annotation.tool == .arrow {
                let angle: CGFloat
                if let control {
                    angle = atan2(last.y - control.y, last.x - control.x)
                } else {
                    angle = atan2(last.y - first.y, last.x - first.x)
                }
                let headLength = max(12, annotation.lineWidth * 3.4)
                let left = CGPoint(
                    x: last.x - cos(angle - .pi / 6) * headLength,
                    y: last.y - sin(angle - .pi / 6) * headLength
                )
                let right = CGPoint(
                    x: last.x - cos(angle + .pi / 6) * headLength,
                    y: last.y - sin(angle + .pi / 6) * headLength
                )
                let head = NSBezierPath()
                head.move(to: last)
                head.line(to: left)
                head.line(to: right)
                head.close()
                head.fill()
            }

        case .rectangle:
            let rect = rectFrom(first, annotation.points.last ?? first)
            guard rect.width > 0.5, rect.height > 0.5 else { return }
            if annotation.sketch {
                drawSketchRectangle(rect, annotation: annotation)
                break
            }
            let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
            path.lineWidth = annotation.lineWidth
            path.lineCapStyle = .round
            apply(annotation.strokeStyle, to: path, lineWidth: annotation.lineWidth)
            path.stroke()

        case .ellipse:
            let rect = rectFrom(first, annotation.points.last ?? first)
            guard rect.width > 0.5, rect.height > 0.5 else { return }
            if annotation.sketch {
                drawSketchEllipse(rect, annotation: annotation)
                break
            }
            let path = NSBezierPath(ovalIn: rect)
            path.lineWidth = annotation.lineWidth
            path.lineCapStyle = .round
            apply(annotation.strokeStyle, to: path, lineWidth: annotation.lineWidth)
            path.stroke()

        case .pen:
            drawStroke(
                annotation,
                color: color,
                style: annotation.strokeStyle
            )

        case .highlighter:
            drawStroke(
                annotation,
                color: color.withAlphaComponent(0.32),
                style: .solid
            )

        case .text:
            drawText(annotation)

        case .redact:
            drawRedaction(annotation, context: redactionContext)
        }
    }

    private static func drawText(_ annotation: Annotation) {
        guard let text = annotation.text, !text.isEmpty else { return }

        if let image = annotation.textImage {
            let rect = annotation.textRect.width > 1
                ? annotation.textRect
                : CGRect(
                    origin: annotation.points.first ?? .zero,
                    size: image.size
                )
            drawImage(image, in: rect)
            return
        }

        guard let origin = annotation.points.first else { return }
        let font = annotation.fontName.flatMap {
            NSFont(name: $0, size: annotation.fontSize)
        } ?? NSFont.systemFont(ofSize: annotation.fontSize, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: annotation.color
        ]

        let graphicsContext = NSGraphicsContext.current
        let isFlipped = graphicsContext?.isFlipped ?? true

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = .zero
        shadow.set()

        if isFlipped {
            (text as NSString).draw(at: origin, withAttributes: attributes)
        } else if let context = graphicsContext?.cgContext {
            context.saveGState()
            context.translateBy(x: origin.x, y: origin.y)
            context.scaleBy(x: 1, y: -1)
            (text as NSString).draw(at: .zero, withAttributes: attributes)
            context.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawRedaction(
        _ annotation: Annotation,
        context: RedactionRenderContext?
    ) {
        guard let first = annotation.points.first,
              let last = annotation.points.last else { return }
        let rect = rectFrom(first, last)
        guard rect.width > 1, rect.height > 1 else { return }

        if annotation.redactionStyle == .solid {
            NSColor.black.setFill()
            NSBezierPath(rect: rect).fill()
            return
        }

        // Re-derive blur/pixelate from the frozen capture at the current rect
        // and selection so moving a redaction never draws stale pixels.
        if let context {
            if let image = RedactionRenderer.makeImage(
                captured: context.captured,
                scale: context.scale,
                selection: context.selection,
                localRect: rect,
                style: annotation.redactionStyle
            ) {
                drawImage(image, in: rect)
                return
            }
            // If processing fails, cover with solid black rather than exposing content.
            NSColor.black.setFill()
            NSBezierPath(rect: rect).fill()
            return
        }

        if let image = annotation.redactionImage {
            drawImage(image, in: rect)
            return
        }

        // Live placeholder while the redaction rectangle is being dragged.
        NSColor.white.withAlphaComponent(0.08).setFill()
        NSBezierPath(rect: rect).fill()

        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1.5
        border.setLineDash([6, 4], count: 2, phase: 0)
        border.stroke()

        let label = annotation.redactionStyle.title
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.8)
        ]
        let size = label.size(withAttributes: attributes)
        label.draw(
            at: CGPoint(
                x: rect.midX - size.width / 2,
                y: rect.midY - size.height / 2
            ),
            withAttributes: attributes
        )
    }

    private static func apply(_ style: StrokeStyle, to path: NSBezierPath, lineWidth: CGFloat) {        switch style {
        case .solid:
            break
        case .dashed:
            let pattern: [CGFloat] = [
                max(5, lineWidth * 2.2),
                max(3, lineWidth * 1.4)
            ]
            path.setLineDash(pattern, count: pattern.count, phase: 0)
        case .dotted:
            let pattern: [CGFloat] = [
                max(0.1, lineWidth * 0.15),
                max(3.5, lineWidth * 2.0)
            ]
            path.setLineDash(pattern, count: pattern.count, phase: 0)
        }
    }

    private static func quadraticControl(
        start: CGPoint,
        end: CGPoint,
        bend: CGPoint?
    ) -> CGPoint? {
        guard let bend else { return nil }
        return CGPoint(
            x: 2 * bend.x - (start.x + end.x) / 2,
            y: 2 * bend.y - (start.y + end.y) / 2
        )
    }

    private struct SketchRNG {
        var state: UInt64

        init(_ seed: UInt64) {
            state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        }

        mutating func unit() -> CGFloat {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return CGFloat(state & 0xFFFFFF) / CGFloat(0xFFFFFF)
        }
    }

    private static func sketchSeed(_ annotation: Annotation) -> UInt64 {
        annotation.sketchSeed != 0
            ? annotation.sketchSeed
            : UInt64(bitPattern: Int64(annotation.id.hashValue))
    }

    private static func drawSketchArrow(
        _ annotation: Annotation,
        from start: CGPoint,
        to end: CGPoint
    ) {
        let seed = sketchSeed(annotation)
        let roughness = annotation.sketchRoughness
        let jitter = max(1.6, annotation.lineWidth * 0.6) * roughness.jitterScale
        let control = quadraticControl(
            start: start,
            end: end,
            bend: annotation.arrowBend
        )

        let points: [CGPoint]
        if let control {
            points = (0...24).map { index in
                quadraticPoint(
                    start: start,
                    control: control,
                    end: end,
                    t: CGFloat(index) / 24
                )
            }
        } else {
            points = (0...12).map { index in
                let t = CGFloat(index) / 12
                return CGPoint(
                    x: start.x + (end.x - start.x) * t,
                    y: start.y + (end.y - start.y) * t
                )
            }
        }

        roughPolyline(
            points,
            color: annotation.color,
            width: annotation.lineWidth,
            jitter: jitter,
            seed: seed,
            passes: roughness.passes
        )

        guard annotation.tool == .arrow else { return }

        let angle: CGFloat
        if let control {
            angle = atan2(end.y - control.y, end.x - control.x)
        } else {
            angle = atan2(end.y - start.y, end.x - start.x)
        }
        drawSketchArrowhead(
            annotation,
            tip: end,
            angle: angle,
            jitter: jitter,
            seed: seed
        )
    }

    private static func drawHeadArm(
        from start: CGPoint,
        to end: CGPoint,
        color: NSColor,
        width: CGFloat,
        jitter: CGFloat,
        bow: CGFloat,
        seed: UInt64
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = max(0.001, hypot(dx, dy))
        let perpendicular = CGPoint(x: -dy / length, y: dx / length)
        let midpoint = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let control = CGPoint(
            x: midpoint.x + perpendicular.x * bow,
            y: midpoint.y + perpendicular.y * bow
        )

        let points = (0...6).map { index in
            quadraticPoint(
                start: start,
                control: control,
                end: end,
                t: CGFloat(index) / 6
            )
        }

        roughPolyline(
            points,
            color: color,
            width: width,
            jitter: jitter,
            seed: seed,
            passes: 1
        )
    }

    private static func drawSketchArrowhead(
        _ annotation: Annotation,
        tip: CGPoint,
        angle: CGFloat,
        jitter: CGFloat,
        seed: UInt64
    ) {
        let color = annotation.color
        let width = annotation.lineWidth

        func arm(_ offset: CGFloat, _ length: CGFloat, _ seedOffset: UInt64) -> CGPoint {
            CGPoint(
                x: tip.x - cos(angle + offset) * length,
                y: tip.y - sin(angle + offset) * length
            )
        }

        switch annotation.arrowhead {
        case .open:
            let length = max(18, width * 5.6)
            let spread = CGFloat.pi / 7.2
            let ahead = CGPoint(
                x: tip.x + cos(angle) * max(1, width * 0.35),
                y: tip.y + sin(angle) * max(1, width * 0.35)
            )

            for (index, offset) in [-spread, spread].enumerated() {
                let end = arm(offset, length, 0)
                drawHeadArm(
                    from: ahead,
                    to: end,
                    color: color,
                    width: width,
                    jitter: jitter * 0.5,
                    bow: (index == 0 ? 1 : -1) * length * 0.05,
                    seed: seed &+ UInt64(0x1111 + index)
                )
            }

        case .double:
            let length = max(16, width * 4)
            for (index, offset) in [-CGFloat.pi / 6, .pi / 6].enumerated() {
                roughLine(
                    arm(offset, length, 0),
                    tip,
                    color: color,
                    width: width,
                    jitter: jitter,
                    seed: seed &+ UInt64(0x1111 + index),
                    passes: annotation.sketchRoughness.passes
                )

                // A shorter second stroke set back from the tip, so the head
                // reads as a double line instead of a blob.
                let apex = CGPoint(
                    x: tip.x - cos(angle) * max(12, width * 2.8),
                    y: tip.y - sin(angle) * max(12, width * 2.8)
                )
                let secondOffset = offset * 1.55
                let secondEnd = CGPoint(
                    x: apex.x - cos(angle + secondOffset) * length * 0.8,
                    y: apex.y - sin(angle + secondOffset) * length * 0.8
                )
                roughLine(
                    secondEnd,
                    apex,
                    color: color,
                    width: width * 0.65,
                    jitter: jitter * 0.7,
                    seed: seed &+ UInt64(0x3333 + index),
                    passes: 1
                )
            }

        case .bar:
            let length = max(11, width * 3.4)
            let perpendicular = CGPoint(x: -sin(angle), y: cos(angle))
            roughLine(
                CGPoint(x: tip.x + perpendicular.x * length, y: tip.y + perpendicular.y * length),
                CGPoint(x: tip.x - perpendicular.x * length, y: tip.y - perpendicular.y * length),
                color: color,
                width: width,
                jitter: jitter,
                seed: seed &+ 0x4444,
                passes: annotation.sketchRoughness.passes
            )

        case .dot:
            let radius = max(3.5, width * 0.95)
            color.setFill()
            NSBezierPath(
                ovalIn: CGRect(
                    x: tip.x - radius,
                    y: tip.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
            ).fill()

        case .triangle:
            let length = max(14, width * 3.6)
            let left = CGPoint(
                x: tip.x - cos(angle - .pi / 6) * length,
                y: tip.y - sin(angle - .pi / 6) * length
            )
            let right = CGPoint(
                x: tip.x - cos(angle + .pi / 6) * length,
                y: tip.y - sin(angle + .pi / 6) * length
            )
            let head = NSBezierPath()
            head.move(to: tip)
            head.line(to: left)
            head.line(to: right)
            head.close()
            color.setFill()
            head.fill()

        case .none:
            break
        }
    }

    private static func drawSketchRectangle(_ rect: CGRect, annotation: Annotation) {
        let seed = sketchSeed(annotation)
        let roughness = annotation.sketchRoughness
        let jitter = max(1.6, annotation.lineWidth * 0.6) * roughness.jitterScale
        let color = annotation.color

        let radius = min(max(7, annotation.lineWidth * 2.4), min(rect.width, rect.height) / 3)
        let outline = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        drawHachure(in: rect, color: color, seed: seed)
        NSGraphicsContext.restoreGraphicsState()

        roughPolyline(
            roundedRectPoints(rect, radius: radius),
            color: color,
            width: annotation.lineWidth,
            jitter: jitter,
            seed: seed,
            passes: roughness.passes,
            closed: true
        )
    }

    private static func drawSketchEllipse(_ rect: CGRect, annotation: Annotation) {
        let seed = sketchSeed(annotation)
        let roughness = annotation.sketchRoughness
        let jitter = max(1.6, annotation.lineWidth * 0.6) * roughness.jitterScale
        let color = annotation.color

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: rect).addClip()
        drawHachure(in: rect, color: color, seed: seed)
        NSGraphicsContext.restoreGraphicsState()

        for pass in 0..<roughness.passes {
            var rng = SketchRNG(seed &+ UInt64(pass) &* 0x9E3779B97F4A7C15)
            let path = NSBezierPath()
            path.lineWidth = annotation.lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            let steps = 34
            for index in 0...steps {
                let angle = CGFloat(index) / CGFloat(steps) * (.pi * 2 + 0.22)
                let amount = (index == 0 || index == steps)
                    ? 0
                    : (rng.unit() - 0.5) * jitter
                let point = CGPoint(
                    x: rect.midX + cos(angle) * (rect.width / 2 + amount),
                    y: rect.midY + sin(angle) * (rect.height / 2 + amount)
                )
                if index == 0 {
                    path.move(to: point)
                } else {
                    path.line(to: point)
                }
            }
            color.withAlphaComponent(color.alphaComponent * (pass == 0 ? 1 : 0.55)).setStroke()
            path.stroke()
        }
    }

    private static func drawHachure(in rect: CGRect, color: NSColor, seed: UInt64) {
        let hachureColor = color.withAlphaComponent(0.10)
        var x = rect.minX - rect.height
        var index: UInt64 = 0
        while x < rect.maxX {
            roughLine(
                CGPoint(x: x, y: rect.minY),
                CGPoint(x: x + rect.height, y: rect.maxY),
                color: hachureColor,
                width: 1.0,
                jitter: 1.0,
                seed: seed &+ index &* 0x9E37,
                passes: 1
            )
            x += 15
            index += 1
        }
    }

    private static func roundedRectPoints(
        _ rect: CGRect,
        radius: CGFloat
    ) -> [CGPoint] {
        let r = min(radius, min(rect.width, rect.height) / 2)
        var points: [CGPoint] = []

        func addArc(center: CGPoint, startAngle: CGFloat) {
            for index in 0...4 {
                let angle = startAngle + CGFloat(index) / 4 * .pi / 2
                points.append(
                    CGPoint(
                        x: center.x + cos(angle) * r,
                        y: center.y + sin(angle) * r
                    )
                )
            }
        }

        func addEdge(from a: CGPoint, to b: CGPoint) {
            for index in 1...3 {
                let t = CGFloat(index) / 4
                points.append(
                    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                )
            }
        }

        let topRight = CGPoint(x: rect.maxX - r, y: rect.minY + r)
        let bottomRight = CGPoint(x: rect.maxX - r, y: rect.maxY - r)
        let bottomLeft = CGPoint(x: rect.minX + r, y: rect.maxY - r)
        let topLeft = CGPoint(x: rect.minX + r, y: rect.minY + r)

        addArc(center: topRight, startAngle: -.pi / 2)
        addEdge(from: CGPoint(x: rect.maxX, y: rect.minY + r), to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        addArc(center: bottomRight, startAngle: 0)
        addEdge(from: CGPoint(x: rect.maxX - r, y: rect.maxY), to: CGPoint(x: rect.minX + r, y: rect.maxY))
        addArc(center: bottomLeft, startAngle: .pi / 2)
        addEdge(from: CGPoint(x: rect.minX, y: rect.maxY - r), to: CGPoint(x: rect.minX, y: rect.minY + r))
        addArc(center: topLeft, startAngle: .pi)
        addEdge(from: CGPoint(x: rect.minX + r, y: rect.minY), to: CGPoint(x: rect.maxX - r, y: rect.minY))

        return points
    }

    private static func roughPolyline(
        _ points: [CGPoint],
        color: NSColor,
        width: CGFloat,
        jitter: CGFloat,
        seed: UInt64,
        passes: Int = 2,
        closed: Bool = false
    ) {
        guard points.count >= 2 else { return }

        for pass in 0..<passes {
            var rng = SketchRNG(seed &+ UInt64(pass) &* 0x9E3779B97F4A7C15)
            let path = NSBezierPath()
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            for index in points.indices {
                let point = points[index]
                let stable = index == points.startIndex || index == points.endIndex - 1
                let offsetX = stable ? 0 : (rng.unit() - 0.5) * jitter
                let offsetY = stable ? 0 : (rng.unit() - 0.5) * jitter
                let adjusted = CGPoint(x: point.x + offsetX, y: point.y + offsetY)
                if index == points.startIndex {
                    path.move(to: adjusted)
                } else {
                    path.line(to: adjusted)
                }
            }
            if closed {
                path.close()
            }
            color.withAlphaComponent(color.alphaComponent * (pass == 0 ? 1 : 0.55)).setStroke()
            path.stroke()
        }
    }

    private static func quadraticPoint(
        start: CGPoint,
        control: CGPoint,
        end: CGPoint,
        t: CGFloat
    ) -> CGPoint {
        let inverse = 1 - t
        let startWeight = inverse * inverse
        let controlWeight = 2 * inverse * t
        let endWeight = t * t
        return CGPoint(
            x: startWeight * start.x + controlWeight * control.x + endWeight * end.x,
            y: startWeight * start.y + controlWeight * control.y + endWeight * end.y
        )
    }

    private static func roughLine(
        _ a: CGPoint,
        _ b: CGPoint,
        color: NSColor,
        width: CGFloat,
        jitter: CGFloat,
        seed: UInt64,
        passes: Int = 2
    ) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = max(0.001, hypot(dx, dy))
        let perpendicular = CGPoint(x: -dy / length, y: dx / length)

        for pass in 0..<passes {
            var rng = SketchRNG(seed &+ UInt64(pass) &* 0x9E3779B97F4A7C15)
            let path = NSBezierPath()
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round

            let steps = 6
            for index in 0...steps {
                let t = CGFloat(index) / CGFloat(steps)
                let base = CGPoint(x: a.x + dx * t, y: a.y + dy * t)
                let amount = (index == 0 || index == steps)
                    ? 0
                    : (rng.unit() - 0.5) * jitter
                let point = CGPoint(
                    x: base.x + perpendicular.x * amount,
                    y: base.y + perpendicular.y * amount
                )
                if index == 0 {
                    path.move(to: point)
                } else {
                    path.line(to: point)
                }
            }
            color.withAlphaComponent(color.alphaComponent * (pass == 0 ? 1 : 0.55)).setStroke()
            path.stroke()
        }
    }

    private static func drawImage(_ image: NSImage, in rect: CGRect) {
        let isFlipped = NSGraphicsContext.current?.isFlipped ?? true
        if isFlipped {
            image.draw(in: rect)
            return
        }

        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: -rect.midX, y: -rect.midY)
        image.draw(in: rect)
        context.restoreGState()
    }

    private static func rectFrom(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(
            x: min(a.x, b.x),
            y: min(a.y, b.y),
            width: abs(a.x - b.x),
            height: abs(a.y - b.y)
        )
    }

    private static func drawStroke(
        _ annotation: Annotation,
        color: NSColor,
        style: StrokeStyle
    ) {
        guard annotation.sketch, annotation.points.count > 1 else {
            drawFreehand(
                annotation.points,
                width: annotation.lineWidth,
                color: color,
                style: style
            )
            return
        }
        let roughness = annotation.sketchRoughness
        let jitter = max(1.6, annotation.lineWidth * 0.6) * roughness.jitterScale
        roughPolyline(
            annotation.points,
            color: color,
            width: annotation.lineWidth,
            jitter: jitter,
            seed: sketchSeed(annotation),
            passes: roughness.passes
        )
    }

    private static func drawFreehand(
        _ points: [CGPoint],
        width: CGFloat,
        color: NSColor,
        style: StrokeStyle
    ) {
        guard let first = points.first else { return }
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        apply(style, to: path, lineWidth: width)

        if points.count == 1 {
            color.setFill()
            let dot = NSBezierPath(
                ovalIn: CGRect(
                    x: first.x - width / 2,
                    y: first.y - width / 2,
                    width: width,
                    height: width
                )
            )
            dot.fill()
            return
        }

        path.move(to: first)
        if points.count > 2 {
            for index in 1..<(points.count - 1) {
                let current = points[index]
                let next = points[index + 1]
                let mid = CGPoint(
                    x: (current.x + next.x) / 2,
                    y: (current.y + next.y) / 2
                )
                let start = path.currentPoint
                let control1 = CGPoint(
                    x: start.x + (current.x - start.x) * 2 / 3,
                    y: start.y + (current.y - start.y) * 2 / 3
                )
                let control2 = CGPoint(
                    x: mid.x + (current.x - mid.x) * 2 / 3,
                    y: mid.y + (current.y - mid.y) * 2 / 3
                )
                path.curve(to: mid, controlPoint1: control1, controlPoint2: control2)
            }
        }
        if let last = points.last {
            path.line(to: last)
        }
        if points.count > 1 {
            color.setStroke()
        }
        path.stroke()
    }
}
