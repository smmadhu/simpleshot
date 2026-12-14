import AppKit
import Foundation

// Renders a sheet of arrow designs for reference.
// Usage: swift scripts/arrow_styles.swift docs/arrow-styles.png

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "docs/arrow-styles.png"

let size = NSSize(width: 1600, height: 1000)
guard let rep = NSBitmapImageRep(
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
) else { exit(1) }
rep.size = size

guard let context = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context

let bounds = NSRect(origin: .zero, size: size)
let background = NSGradient(colors: [
    NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 1),
    NSColor(srgbRed: 0.08, green: 0.10, blue: 0.18, alpha: 1)
])
background?.draw(in: bounds, angle: -70)

let titleAttributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 30, weight: .bold),
    .foregroundColor: NSColor.white.withAlphaComponent(0.95)
]
"Arrow designs".draw(
    at: NSPoint(x: 50, y: 925),
    withAttributes: titleAttributes
)

let subtitleAttributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.45)
]
"A small style menu can sit next to the Arrow tool — color, width and dashed/dotted still apply."
    .draw(at: NSPoint(x: 52, y: 895), withAttributes: subtitleAttributes)

struct Card {
    let title: String
    let color: NSColor
    let draw: (NSRect, NSColor) -> Void
}

func roundedCard(_ rect: NSRect) {
    NSColor.white.withAlphaComponent(0.035).setFill()
    let path = NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16)
    path.fill()
    NSColor.white.withAlphaComponent(0.075).setStroke()
    path.lineWidth = 1
    path.stroke()
}

func label(_ text: String, in rect: NSRect) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor.white.withAlphaComponent(0.78)
    ]
    text.draw(at: NSPoint(x: rect.minX + 22, y: rect.minY + 20), withAttributes: attributes)
}

func head(
    at tip: CGPoint,
    angle: CGFloat,
    color: NSColor,
    length: CGFloat,
    open: Bool
) {
    let left = CGPoint(
        x: tip.x - cos(angle - .pi / 6) * length,
        y: tip.y - sin(angle - .pi / 6) * length
    )
    let right = CGPoint(
        x: tip.x - cos(angle + .pi / 6) * length,
        y: tip.y - sin(angle + .pi / 6) * length
    )

    if open {
        color.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 4
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: left)
        path.line(to: tip)
        path.line(to: right)
        path.stroke()
    } else {
        color.setFill()
        let path = NSBezierPath()
        path.move(to: tip)
        path.line(to: left)
        path.line(to: right)
        path.close()
        path.fill()
    }
}

func lineArrow(
    from start: CGPoint,
    to end: CGPoint,
    color: NSColor,
    width: CGFloat = 4.5,
    open: Bool = false,
    double: Bool = false,
    dash: [CGFloat]? = nil,
    dotTail: Bool = false
) {
    let angle = atan2(end.y - start.y, end.x - start.x)
    let headLength: CGFloat = 18
    let bodyEnd = CGPoint(
        x: end.x - cos(angle) * (open ? 0 : headLength * 0.55),
        y: end.y - sin(angle) * (open ? 0 : headLength * 0.55)
    )
    let bodyStart: CGPoint
    if double {
        bodyStart = CGPoint(
            x: start.x + cos(angle) * headLength * 0.55,
            y: start.y + sin(angle) * headLength * 0.55
        )
    } else {
        bodyStart = start
    }

    color.setStroke()
    let path = NSBezierPath()
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    if let dash {
        path.setLineDash(dash, count: dash.count, phase: 0)
    }
    path.move(to: bodyStart)
    path.line(to: bodyEnd)
    path.stroke()

    if dotTail {
        color.setFill()
        NSBezierPath(
            ovalIn: CGRect(x: start.x - 5, y: start.y - 5, width: 10, height: 10)
        ).fill()
    }

    head(at: end, angle: angle, color: color, length: headLength, open: open)
    if double {
        head(at: start, angle: angle + .pi, color: color, length: headLength, open: open)
    }
}

func curvedArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let control1 = CGPoint(x: (start.x + end.x) / 2, y: end.y + 95)
    let control2 = CGPoint(x: (start.x + end.x) / 2, y: end.y + 95)
    let path = NSBezierPath()
    path.lineWidth = 4.5
    path.lineCapStyle = .round
    path.move(to: start)
    path.curve(to: end, controlPoint1: control1, controlPoint2: control2)
    color.setStroke()
    path.stroke()

    let angle = atan2(end.y - control2.y, end.x - control2.x)
    head(at: end, angle: angle, color: color, length: 18, open: false)
}

func elbowArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let bend = CGPoint(x: (start.x + end.x) / 2, y: start.y)
    let path = NSBezierPath()
    path.lineWidth = 4.5
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.move(to: start)
    path.line(to: bend)
    path.line(to: end)
    color.setStroke()
    path.stroke()

    let angle = atan2(end.y - bend.y, end.x - bend.x)
    head(at: end, angle: angle, color: color, length: 18, open: false)
}

func blockArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let angle = atan2(end.y - start.y, end.x - start.x)
    let perpendicular = angle + .pi / 2
    let shaft: CGFloat = 9
    let headHalf: CGFloat = 22
    let headLength: CGFloat = 30
    let base = CGPoint(
        x: end.x - cos(angle) * headLength,
        y: end.y - sin(angle) * headLength
    )

    func offset(_ point: CGPoint, _ amount: CGFloat) -> CGPoint {
        CGPoint(
            x: point.x + cos(perpendicular) * amount,
            y: point.y + sin(perpendicular) * amount
        )
    }

    let path = NSBezierPath()
    path.move(to: offset(start, shaft))
    path.line(to: offset(base, shaft))
    path.line(to: offset(base, headHalf))
    path.line(to: end)
    path.line(to: offset(base, -headHalf))
    path.line(to: offset(base, -shaft))
    path.line(to: offset(start, -shaft))
    path.close()
    color.setFill()
    path.fill()
}

func sketchArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let control = CGPoint(
        x: (start.x + end.x) / 2,
        y: (start.y + end.y) / 2 + 18
    )
    for offset in [-1.2, 1.2] {
        let path = NSBezierPath()
        path.lineWidth = 3.2
        path.lineCapStyle = .round
        path.move(to: CGPoint(x: start.x, y: start.y + offset))
        path.curve(
            to: CGPoint(x: end.x, y: end.y + offset),
            controlPoint1: CGPoint(x: control.x, y: control.y + offset),
            controlPoint2: CGPoint(x: control.x, y: control.y + offset)
        )
        color.withAlphaComponent(0.75).setStroke()
        path.stroke()
    }

    let angle = atan2(end.y - control.y, end.x - control.x)
    head(at: end, angle: angle, color: color, length: 18, open: true)
    color.setStroke()
    let tail = NSBezierPath()
    tail.lineWidth = 3
    tail.lineCapStyle = .round
    tail.move(to: start)
    tail.line(to: CGPoint(x: start.x - 14, y: start.y + 8))
    tail.stroke()
}

func glowArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color.withAlphaComponent(0.85)
    shadow.shadowBlurRadius = 18
    shadow.shadowOffset = .zero
    shadow.set()
    lineArrow(from: start, to: end, color: color, width: 5.5)
    NSGraphicsContext.restoreGraphicsState()
    lineArrow(from: start, to: end, color: NSColor.white.withAlphaComponent(0.9), width: 2)
}

let cards: [Card] = [
    Card(title: "Classic filled", color: NSColor(srgbRed: 0.23, green: 0.51, blue: 0.98, alpha: 1)) { rect, color in
        lineArrow(from: CGPoint(x: rect.minX + 52, y: rect.minY + 112), to: CGPoint(x: rect.maxX - 52, y: rect.minY + 112), color: color)
    },
    Card(title: "Open head", color: NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1)) { rect, color in
        lineArrow(from: CGPoint(x: rect.minX + 52, y: rect.minY + 112), to: CGPoint(x: rect.maxX - 52, y: rect.minY + 112), color: color, open: true)
    },
    Card(title: "Double ended", color: NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 1)) { rect, color in
        lineArrow(from: CGPoint(x: rect.minX + 62, y: rect.minY + 92), to: CGPoint(x: rect.maxX - 62, y: rect.minY + 132), color: color, double: true)
    },
    Card(title: "Curved", color: NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1)) { rect, color in
        curvedArrow(
            from: CGPoint(x: rect.minX + 58, y: rect.minY + 72),
            to: CGPoint(x: rect.maxX - 58, y: rect.minY + 128),
            color: color
        )
    },
    Card(title: "Elbow", color: NSColor(srgbRed: 0.75, green: 0.36, blue: 0.95, alpha: 1)) { rect, color in
        elbowArrow(
            from: CGPoint(x: rect.minX + 62, y: rect.minY + 72),
            to: CGPoint(x: rect.midX + 20, y: rect.minY + 158),
            color: color
        )
    },
    Card(title: "Dot tail", color: NSColor(srgbRed: 1.0, green: 0.62, blue: 0.04, alpha: 1)) { rect, color in
        lineArrow(
            from: CGPoint(x: rect.minX + 62, y: rect.minY + 108),
            to: CGPoint(x: rect.maxX - 58, y: rect.minY + 118),
            color: color,
            dotTail: true
        )
    },
    Card(title: "Block arrow", color: NSColor(srgbRed: 0.92, green: 0.92, blue: 0.96, alpha: 1)) { rect, color in
        blockArrow(
            from: CGPoint(x: rect.minX + 58, y: rect.minY + 100),
            to: CGPoint(x: rect.maxX - 58, y: rect.minY + 124),
            color: color
        )
    },
    Card(title: "Sketch", color: NSColor(srgbRed: 0.39, green: 0.82, blue: 1.0, alpha: 1)) { rect, color in
        sketchArrow(
            from: CGPoint(x: rect.minX + 58, y: rect.minY + 96),
            to: CGPoint(x: rect.maxX - 58, y: rect.minY + 126),
            color: color
        )
    },
    Card(title: "Glow / neon", color: NSColor(srgbRed: 1.0, green: 0.22, blue: 0.37, alpha: 1)) { rect, color in
        glowArrow(
            from: CGPoint(x: rect.minX + 58, y: rect.minY + 108),
            to: CGPoint(x: rect.maxX - 58, y: rect.minY + 108),
            color: color
        )
    }
]

let margin: CGFloat = 50
let gap: CGFloat = 30
let cardWidth: CGFloat = 480
let cardHeight: CGFloat = 245

for (index, card) in cards.enumerated() {
    let column = index % 3
    let row = index / 3
    let rect = NSRect(
        x: margin + CGFloat(column) * (cardWidth + gap),
        y: 640 - CGFloat(row) * (cardHeight + gap),
        width: cardWidth,
        height: cardHeight
    )
    roundedCard(rect)
    card.draw(rect, card.color)
    label(card.title, in: rect)
}

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { exit(2) }
try data.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
