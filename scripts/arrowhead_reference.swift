import AppKit
import Foundation

// Generic arrowhead reference inspired by common sketch tools such as
// Excalidraw. No Excalidraw code or assets are used.
// Usage: swift scripts/arrowhead_reference.swift docs/arrowhead-reference.png

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "docs/arrowhead-reference.png"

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
NSGradient(colors: [
    NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 1),
    NSColor(srgbRed: 0.08, green: 0.10, blue: 0.18, alpha: 1)
])?.draw(in: bounds, angle: -70)

let titleAttributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 30, weight: .bold),
    .foregroundColor: NSColor.white.withAlphaComponent(0.95)
]
"Arrowhead reference".draw(at: NSPoint(x: 40, y: 928), withAttributes: titleAttributes)

let subtitleAttributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.45)
]
"Excalidraw-like head styles and combinations — generic reference, no Excalidraw assets copied."
    .draw(at: NSPoint(x: 42, y: 898), withAttributes: subtitleAttributes)

enum HeadStyle {
    case none
    case open
    case bar
    case dot
    case triangle
    case circle
    case diamond
}

func head(
    _ style: HeadStyle,
    at tip: CGPoint,
    angle: CGFloat,
    color: NSColor,
    size headSize: CGFloat = 20,
    lineWidth: CGFloat = 4
) {
    guard style != .none else { return }

    let perpendicular = angle + .pi / 2
    let left = CGPoint(
        x: tip.x - cos(angle - .pi / 6) * headSize,
        y: tip.y - sin(angle - .pi / 6) * headSize
    )
    let right = CGPoint(
        x: tip.x - cos(angle + .pi / 6) * headSize,
        y: tip.y - sin(angle + .pi / 6) * headSize
    )

    switch style {
    case .none:
        break

    case .open:
        color.setStroke()
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: left)
        path.line(to: tip)
        path.line(to: right)
        path.stroke()

    case .bar:
        color.setStroke()
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.move(to: CGPoint(
            x: tip.x + cos(perpendicular) * headSize * 0.55,
            y: tip.y + sin(perpendicular) * headSize * 0.55
        ))
        path.line(to: CGPoint(
            x: tip.x - cos(perpendicular) * headSize * 0.55,
            y: tip.y - sin(perpendicular) * headSize * 0.55
        ))
        path.stroke()

    case .dot:
        color.setFill()
        NSBezierPath(ovalIn: CGRect(
            x: tip.x - 5,
            y: tip.y - 5,
            width: 10,
            height: 10
        )).fill()

    case .triangle:
        color.setFill()
        let path = NSBezierPath()
        path.move(to: tip)
        path.line(to: left)
        path.line(to: right)
        path.close()
        path.fill()

    case .circle:
        color.setStroke()
        let path = NSBezierPath(ovalIn: CGRect(
            x: tip.x - 6.5,
            y: tip.y - 6.5,
            width: 13,
            height: 13
        ))
        path.lineWidth = lineWidth
        path.stroke()

    case .diamond:
        color.setFill()
        let path = NSBezierPath()
        path.move(to: tip)
        path.line(to: CGPoint(
            x: tip.x - cos(angle) * headSize * 0.5 + cos(perpendicular) * headSize * 0.45,
            y: tip.y - sin(angle) * headSize * 0.5 + sin(perpendicular) * headSize * 0.45
        ))
        path.line(to: CGPoint(
            x: tip.x - cos(angle) * headSize,
            y: tip.y - sin(angle) * headSize
        ))
        path.line(to: CGPoint(
            x: tip.x - cos(angle) * headSize * 0.5 - cos(perpendicular) * headSize * 0.45,
            y: tip.y - sin(angle) * headSize * 0.5 - sin(perpendicular) * headSize * 0.45
        ))
        path.close()
        path.fill()
    }
}

func drawArrow(
    from start: CGPoint,
    to end: CGPoint,
    color: NSColor,
    startHead: HeadStyle = .none,
    endHead: HeadStyle = .triangle,
    curved: Bool = false,
    elbow: Bool = false,
    sketchy: Bool = false
) {
    let control: CGPoint? = curved
        ? CGPoint(x: (start.x + end.x) / 2, y: end.y + 80)
        : nil
    let angle: CGFloat
    if let control {
        angle = atan2(end.y - control.y, end.x - control.x)
    } else if elbow {
        let bend = CGPoint(x: (start.x + end.x) / 2, y: start.y)
        angle = atan2(end.y - bend.y, end.x - bend.x)
    } else {
        angle = atan2(end.y - start.y, end.x - start.x)
    }

    if sketchy {
        let control = CGPoint(
            x: (start.x + end.x) / 2,
            y: (start.y + end.y) / 2 + 12
        )
        for offset in [-1.2, 1.2] {
            let path = NSBezierPath()
            path.lineWidth = 3
            path.lineCapStyle = .round
            path.move(to: CGPoint(x: start.x, y: start.y + offset))
            path.curve(
                to: CGPoint(x: end.x, y: end.y + offset),
                controlPoint1: CGPoint(x: control.x, y: control.y + offset),
                controlPoint2: CGPoint(x: control.x, y: control.y + offset)
            )
            color.withAlphaComponent(0.8).setStroke()
            path.stroke()
        }
    } else {
        let path = NSBezierPath()
        path.lineWidth = 4
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: start)
        if let control {
            let c1 = CGPoint(
                x: start.x + (control.x - start.x) * 2 / 3,
                y: start.y + (control.y - start.y) * 2 / 3
            )
            let c2 = CGPoint(
                x: end.x + (control.x - end.x) * 2 / 3,
                y: end.y + (control.y - end.y) * 2 / 3
            )
            path.curve(to: end, controlPoint1: c1, controlPoint2: c2)
        } else if elbow {
            let bend = CGPoint(x: (start.x + end.x) / 2, y: start.y)
            path.line(to: bend)
            path.line(to: end)
        } else {
            path.line(to: end)
        }
        color.setStroke()
        path.stroke()
    }

    head(endHead, at: end, angle: angle, color: color)
    head(startHead, at: start, angle: angle + .pi, color: color)
}

func card(_ rect: NSRect) {
    NSColor.white.withAlphaComponent(0.035).setFill()
    let path = NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16)
    path.fill()
    NSColor.white.withAlphaComponent(0.075).setStroke()
    path.lineWidth = 1
    path.stroke()
}

func label(_ text: String, in rect: NSRect) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
        .foregroundColor: NSColor.white.withAlphaComponent(0.78)
    ]
    text.draw(at: NSPoint(x: rect.minX + 18, y: rect.minY + 16), withAttributes: attributes)
}

struct Example {
    let title: String
    let color: NSColor
    let startHead: HeadStyle
    let endHead: HeadStyle
    let curved: Bool
    let elbow: Bool
    let sketchy: Bool
}

let examples: [Example] = [
    Example(title: "Open V", color: NSColor(srgbRed: 0.23, green: 0.51, blue: 0.98, alpha: 1), startHead: .none, endHead: .open, curved: false, elbow: false, sketchy: false),
    Example(title: "Bar", color: NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1), startHead: .none, endHead: .bar, curved: false, elbow: false, sketchy: false),
    Example(title: "Dot", color: NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 1), startHead: .none, endHead: .dot, curved: false, elbow: false, sketchy: false),
    Example(title: "Triangle", color: NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1), startHead: .none, endHead: .triangle, curved: false, elbow: false, sketchy: false),
    Example(title: "Circle", color: NSColor(srgbRed: 0.75, green: 0.36, blue: 0.95, alpha: 1), startHead: .none, endHead: .circle, curved: false, elbow: false, sketchy: false),
    Example(title: "Diamond", color: NSColor(srgbRed: 1.0, green: 0.62, blue: 0.04, alpha: 1), startHead: .none, endHead: .diamond, curved: false, elbow: false, sketchy: false),
    Example(title: "Double triangle", color: NSColor(srgbRed: 0.92, green: 0.92, blue: 0.96, alpha: 1), startHead: .triangle, endHead: .triangle, curved: false, elbow: false, sketchy: false),
    Example(title: "Dot tail + triangle", color: NSColor(srgbRed: 0.39, green: 0.82, blue: 1.0, alpha: 1), startHead: .dot, endHead: .triangle, curved: false, elbow: false, sketchy: false),
    Example(title: "Bar tail + open", color: NSColor(srgbRed: 1.0, green: 0.22, blue: 0.37, alpha: 1), startHead: .bar, endHead: .open, curved: false, elbow: false, sketchy: false),
    Example(title: "Curved + triangle", color: NSColor(srgbRed: 0.23, green: 0.51, blue: 0.98, alpha: 1), startHead: .none, endHead: .triangle, curved: true, elbow: false, sketchy: false),
    Example(title: "Elbow + triangle", color: NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1), startHead: .none, endHead: .triangle, curved: false, elbow: true, sketchy: false),
    Example(title: "Sketchy + open", color: NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 1), startHead: .none, endHead: .open, curved: false, elbow: false, sketchy: true)
]

let margin: CGFloat = 40
let gap: CGFloat = 20
let cardWidth: CGFloat = 365
let cardHeight: CGFloat = 250

for (index, example) in examples.enumerated() {
    let column = index % 4
    let row = index / 4
    let rect = NSRect(
        x: margin + CGFloat(column) * (cardWidth + gap),
        y: 640 - CGFloat(row) * (cardHeight + gap),
        width: cardWidth,
        height: cardHeight
    )
    card(rect)
    let start = CGPoint(
        x: rect.minX + 38,
        y: rect.minY + (example.elbow ? 90 : 130)
    )
    let end = CGPoint(
        x: rect.maxX - 38,
        y: rect.minY + (example.elbow ? 180 : 130)
    )
    drawArrow(
        from: start,
        to: end,
        color: example.color,
        startHead: example.startHead,
        endHead: example.endHead,
        curved: example.curved,
        elbow: example.elbow,
        sketchy: example.sketchy
    )
    label(example.title, in: rect)
}

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { exit(2) }
try data.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
