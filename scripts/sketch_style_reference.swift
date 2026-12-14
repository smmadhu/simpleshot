import AppKit
import Foundation

// Generates a hand-drawn / Excalidraw-like style reference.
// Generic visual reference only — no Excalidraw code, fonts, or assets are used.
// Usage: swift scripts/sketch_style_reference.swift docs/sketch-style-reference.png

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "docs/sketch-style-reference.png"

let size = NSSize(width: 1600, height: 1100)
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

let ink = NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1)
let mutedInk = NSColor(srgbRed: 0.38, green: 0.41, blue: 0.46, alpha: 1)
let red = NSColor(srgbRed: 0.88, green: 0.19, blue: 0.19, alpha: 1)
let blue = NSColor(srgbRed: 0.10, green: 0.44, blue: 0.76, alpha: 1)
let green = NSColor(srgbRed: 0.18, green: 0.62, blue: 0.27, alpha: 1)
let orange = NSColor(srgbRed: 0.94, green: 0.55, blue: 0.0, alpha: 1)
let yellow = NSColor(srgbRed: 1.0, green: 0.83, blue: 0.23, alpha: 1)

func title(_ text: String, at point: CGPoint, size: CGFloat, color: NSColor) {
    text.draw(
        at: point,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: color
        ]
    )
}

func subtitle(_ text: String, at point: CGPoint) {
    text.draw(
        at: point,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.45)
        ]
    )
}

func paperCard(_ rect: NSRect) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 18
    shadow.shadowOffset = NSSize(width: 0, height: -6)
    shadow.set()
    NSColor(srgbRed: 0.97, green: 0.95, blue: 0.90, alpha: 1).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSColor.black.withAlphaComponent(0.08).setStroke()
    let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
    border.lineWidth = 1
    border.stroke()
}

func sectionHeader(_ text: String, in rect: NSRect) {
    text.draw(
        at: NSPoint(x: rect.minX + 24, y: rect.maxY - 34),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: mutedInk,
            .kern: 1.1
        ]
    )
}

func caption(_ text: String, at point: CGPoint, color: NSColor = mutedInk) {
    text.draw(
        at: point,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: color
        ]
    )
}

// MARK: - Rough drawing

struct LCG {
    var state: UInt64
    mutating func unit() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }
}

var rng = LCG(state: 0xC0FFEE)

func roughLine(
    _ a: CGPoint,
    _ b: CGPoint,
    color: NSColor,
    width: CGFloat = 3,
    jitter: CGFloat = 2,
    passes: Int = 2
) {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let length = max(0.001, hypot(dx, dy))
    let perpendicular = CGPoint(x: -dy / length, y: dx / length)

    for pass in 0..<passes {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        let steps = 6
        for index in 0...steps {
            let t = CGFloat(index) / CGFloat(steps)
            let base = CGPoint(x: a.x + dx * t, y: a.y + dy * t)
            let amount = (index == 0 || index == steps) ? 0 : (rng.unit() - 0.5) * jitter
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

        color.withAlphaComponent(pass == 0 ? 1 : 0.55).setStroke()
        path.stroke()
    }
}

func cleanArrow(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let angle = atan2(end.y - start.y, end.x - start.x)
    let path = NSBezierPath()
    path.lineWidth = 4
    path.lineCapStyle = .round
    path.move(to: start)
    path.line(to: end)
    color.setStroke()
    path.stroke()

    let headLength: CGFloat = 18
    let left = CGPoint(
        x: end.x - cos(angle - .pi / 6) * headLength,
        y: end.y - sin(angle - .pi / 6) * headLength
    )
    let right = CGPoint(
        x: end.x - cos(angle + .pi / 6) * headLength,
        y: end.y - sin(angle + .pi / 6) * headLength
    )
    color.setFill()
    let head = NSBezierPath()
    head.move(to: end)
    head.line(to: left)
    head.line(to: right)
    head.close()
    head.fill()
}

func roughArrow(
    from start: CGPoint,
    to end: CGPoint,
    color: NSColor,
    jitter: CGFloat = 2.5,
    headSize: CGFloat = 20
) {
    roughLine(start, end, color: color, width: 3, jitter: jitter)
    let angle = atan2(end.y - start.y, end.x - start.x)
    let left = CGPoint(
        x: end.x - cos(angle - .pi / 6) * headSize,
        y: end.y - sin(angle - .pi / 6) * headSize
    )
    let right = CGPoint(
        x: end.x - cos(angle + .pi / 6) * headSize,
        y: end.y - sin(angle + .pi / 6) * headSize
    )
    roughLine(left, end, color: color, width: 3, jitter: jitter * 0.8)
    roughLine(right, end, color: color, width: 3, jitter: jitter * 0.8)
}

func roughCurvedArrow(
    from start: CGPoint,
    to end: CGPoint,
    control: CGPoint,
    color: NSColor,
    jitter: CGFloat = 2.2
) {
    for pass in 0..<2 {
        let path = NSBezierPath()
        path.lineWidth = 3
        path.lineCapStyle = .round
        let c1 = CGPoint(
            x: start.x + (control.x - start.x) * 2 / 3,
            y: start.y + (control.y - start.y) * 2 / 3
        )
        let c2 = CGPoint(
            x: end.x + (control.x - end.x) * 2 / 3,
            y: end.y + (control.y - end.y) * 2 / 3
        )
        path.move(to: CGPoint(x: start.x + (rng.unit() - 0.5) * jitter, y: start.y))
        path.curve(
            to: CGPoint(x: end.x + (rng.unit() - 0.5) * jitter, y: end.y),
            controlPoint1: CGPoint(x: c1.x + (rng.unit() - 0.5) * jitter, y: c1.y),
            controlPoint2: CGPoint(x: c2.x + (rng.unit() - 0.5) * jitter, y: c2.y)
        )
        color.withAlphaComponent(pass == 0 ? 1 : 0.6).setStroke()
        path.stroke()
    }

    let angle = atan2(end.y - control.y, end.x - control.x)
    let headSize: CGFloat = 20
    let left = CGPoint(
        x: end.x - cos(angle - .pi / 6) * headSize,
        y: end.y - sin(angle - .pi / 6) * headSize
    )
    let right = CGPoint(
        x: end.x - cos(angle + .pi / 6) * headSize,
        y: end.y - sin(angle + .pi / 6) * headSize
    )
    roughLine(left, end, color: color, width: 3, jitter: jitter)
    roughLine(right, end, color: color, width: 3, jitter: jitter)
}

func roughRect(_ rect: NSRect, color: NSColor, jitter: CGFloat = 2, hachure: Bool = false) {
    if hachure {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: rect).addClip()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            roughLine(
                CGPoint(x: x, y: rect.minY),
                CGPoint(x: x + rect.height, y: rect.maxY),
                color: color.withAlphaComponent(0.5),
                width: 1.4,
                jitter: jitter * 0.6,
                passes: 1
            )
            x += 12
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    let topLeft = CGPoint(x: rect.minX, y: rect.maxY)
    let topRight = CGPoint(x: rect.maxX, y: rect.maxY)
    let bottomRight = CGPoint(x: rect.maxX, y: rect.minY)
    let bottomLeft = CGPoint(x: rect.minX, y: rect.minY)
    roughLine(topLeft, topRight, color: color, width: 3, jitter: jitter)
    roughLine(topRight, bottomRight, color: color, width: 3, jitter: jitter)
    roughLine(bottomRight, bottomLeft, color: color, width: 3, jitter: jitter)
    roughLine(bottomLeft, topLeft, color: color, width: 3, jitter: jitter)
}

func roughEllipse(in rect: NSRect, color: NSColor, jitter: CGFloat = 2.2) {
    for pass in 0..<2 {
        let path = NSBezierPath()
        path.lineWidth = 3
        path.lineJoinStyle = .round
        let steps = 28
        for index in 0...steps {
            let angle = CGFloat(index) / CGFloat(steps) * .pi * 2
            let jitterAmount = index == 0 || index == steps ? 0 : (rng.unit() - 0.5) * jitter
            let x = rect.midX + cos(angle) * (rect.width / 2 + jitterAmount)
            let y = rect.midY + sin(angle) * (rect.height / 2 + jitterAmount)
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.line(to: CGPoint(x: x, y: y))
            }
        }
        color.withAlphaComponent(pass == 0 ? 1 : 0.55).setStroke()
        path.stroke()
    }
}

func roughMarker(from start: CGPoint, to end: CGPoint, color: NSColor) {
    let path = NSBezierPath()
    path.lineWidth = 13
    path.lineCapStyle = .round
    path.move(to: start)
    path.line(to: end)
    color.withAlphaComponent(0.32).setStroke()
    path.stroke()

    roughLine(start, end, color: color.withAlphaComponent(0.7), width: 1.2, jitter: 1.5, passes: 1)
}

// MARK: - Canvas

title("Hand-drawn / sketch style", at: CGPoint(x: 40, y: 1034), size: 30, color: NSColor.white.withAlphaComponent(0.95))
subtitle(
    "Generic style reference — Excalidraw is named for comparison only; bundled fonts are OFL (see Resources/Fonts).",
    at: CGPoint(x: 42, y: 1004)
)

// Clean vs sketch
let compareRect = NSRect(x: 40, y: 680, width: 740, height: 290)
paperCard(compareRect)
sectionHeader("CLEAN VS SKETCH", in: compareRect)
cleanArrow(
    from: CGPoint(x: compareRect.minX + 60, y: compareRect.minY + 155),
    to: CGPoint(x: compareRect.minX + 310, y: compareRect.minY + 155),
    color: blue
)
NSColor(srgbRed: 0.10, green: 0.44, blue: 0.76, alpha: 1).setStroke()
let cleanBox = NSBezierPath(roundedRect: NSRect(x: compareRect.minX + 80, y: compareRect.minY + 78, width: 200, height: 52), xRadius: 8, yRadius: 8)
cleanBox.lineWidth = 3
cleanBox.stroke()
"Clean".draw(
    at: CGPoint(x: compareRect.minX + 60, y: compareRect.minY + 38),
    withAttributes: [
        .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
        .foregroundColor: ink
    ]
)
caption("precise, quiet, technical", at: CGPoint(x: compareRect.minX + 145, y: compareRect.minY + 44))

roughArrow(
    from: CGPoint(x: compareRect.minX + 430, y: compareRect.minY + 155),
    to: CGPoint(x: compareRect.minX + 680, y: compareRect.minY + 155),
    color: red,
    jitter: 3
)
roughRect(
    NSRect(x: compareRect.minX + 450, y: compareRect.minY + 78, width: 200, height: 52),
    color: red,
    jitter: 2.4
)
"Sketch".draw(
    at: CGPoint(x: compareRect.minX + 430, y: compareRect.minY + 38),
    withAttributes: [
        .font: NSFont(name: "Bradley Hand", size: 27) ?? NSFont.systemFont(ofSize: 24, weight: .semibold),
        .foregroundColor: red
    ]
)
caption("warm, casual, hand-made", at: CGPoint(x: compareRect.minX + 515, y: compareRect.minY + 44))

// Divider
NSColor.black.withAlphaComponent(0.08).setStroke()
let divider = NSBezierPath()
divider.move(to: CGPoint(x: compareRect.midX, y: compareRect.minY + 30))
divider.line(to: CGPoint(x: compareRect.midX, y: compareRect.maxY - 50))
divider.lineWidth = 1
divider.stroke()

// Fonts
let fontsRect = NSRect(x: 810, y: 680, width: 750, height: 290)
paperCard(fontsRect)
sectionHeader("HANDWRITTEN FONTS", in: fontsRect)

let fontSamples: [(String, String)] = [
    ("Bradley Hand", "Screenshot notes"),
    ("Noteworthy", "Screenshot notes"),
    ("Chalkboard SE", "Screenshot notes"),
    ("Marker Felt", "Screenshot notes")
]

for (index, sample) in fontSamples.enumerated() {
    let y = fontsRect.minY + 220 - CGFloat(index) * 52
    let font = NSFont(name: sample.0, size: 24)
        ?? NSFont.systemFont(ofSize: 22, weight: .medium)
    sample.1.draw(
        at: CGPoint(x: fontsRect.minX + 30, y: y),
        withAttributes: [.font: font, .foregroundColor: ink]
    )
    caption(
        sample.0,
        at: CGPoint(x: fontsRect.maxX - 190, y: y + 8)
    )
}

caption(
    "macOS system fonts — available by name on every Mac.",
    at: CGPoint(x: fontsRect.minX + 30, y: fontsRect.minY + 22)
)

// Roughness
let roughnessRect = NSRect(x: 40, y: 350, width: 740, height: 300)
paperCard(roughnessRect)
sectionHeader("ROUGHNESS", in: roughnessRect)

let roughnessRows: [(String, CGFloat, NSColor)] = [
    ("Clean", 0, blue),
    ("Light sketch", 2.4, ink),
    ("Heavy sketch", 6.5, ink)
]

for (index, row) in roughnessRows.enumerated() {
    let y = roughnessRect.minY + 210 - CGFloat(index) * 72
    row.0.draw(
        at: CGPoint(x: roughnessRect.minX + 30, y: y - 8),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: ink
        ]
    )
    if row.1 == 0 {
        cleanArrow(
            from: CGPoint(x: roughnessRect.minX + 180, y: y),
            to: CGPoint(x: roughnessRect.maxX - 40, y: y),
            color: row.2
        )
    } else {
        roughArrow(
            from: CGPoint(x: roughnessRect.minX + 180, y: y),
            to: CGPoint(x: roughnessRect.maxX - 40, y: y),
            color: row.2,
            jitter: row.1
        )
    }
}

// Sketchy shapes
let shapesRect = NSRect(x: 810, y: 350, width: 750, height: 300)
paperCard(shapesRect)
sectionHeader("SKETCHY SHAPES", in: shapesRect)

roughRect(
    NSRect(x: shapesRect.minX + 30, y: shapesRect.minY + 130, width: 180, height: 90),
    color: blue,
    jitter: 2.2,
    hachure: true
)
caption("hachure fill", at: CGPoint(x: shapesRect.minX + 30, y: shapesRect.minY + 105))

roughEllipse(
    in: NSRect(x: shapesRect.minX + 245, y: shapesRect.minY + 130, width: 160, height: 90),
    color: green,
    jitter: 2.4
)
caption("rough ellipse", at: CGPoint(x: shapesRect.minX + 245, y: shapesRect.minY + 105))

roughArrow(
    from: CGPoint(x: shapesRect.minX + 450, y: shapesRect.minY + 175),
    to: CGPoint(x: shapesRect.maxX - 35, y: shapesRect.minY + 175),
    color: red,
    jitter: 2.6
)
caption("open arrow", at: CGPoint(x: shapesRect.minX + 450, y: shapesRect.minY + 140))

roughMarker(
    from: CGPoint(x: shapesRect.minX + 30, y: shapesRect.minY + 55),
    to: CGPoint(x: shapesRect.minX + 330, y: shapesRect.minY + 55),
    color: yellow
)
caption("marker underline", at: CGPoint(x: shapesRect.minX + 30, y: shapesRect.minY + 30))

roughCurvedArrow(
    from: CGPoint(x: shapesRect.minX + 450, y: shapesRect.minY + 70),
    to: CGPoint(x: shapesRect.maxX - 40, y: shapesRect.minY + 40),
    control: CGPoint(x: shapesRect.minX + 580, y: shapesRect.minY + 115),
    color: orange
)
caption("curved arrow", at: CGPoint(x: shapesRect.minX + 450, y: shapesRect.minY + 20))

// Composition
let compositionRect = NSRect(x: 40, y: 40, width: 1520, height: 280)
paperCard(compositionRect)
sectionHeader("COMPOSITION", in: compositionRect)

let panel = NSRect(
    x: compositionRect.minX + 30,
    y: compositionRect.minY + 22,
    width: compositionRect.width - 60,
    height: 215
)
NSColor.white.setFill()
NSBezierPath(roundedRect: panel, xRadius: 10, yRadius: 10).fill()
NSColor.black.withAlphaComponent(0.08).setStroke()
let panelBorder = NSBezierPath(roundedRect: panel, xRadius: 10, yRadius: 10)
panelBorder.lineWidth = 1
panelBorder.stroke()

let titleBar = NSRect(x: panel.minX, y: panel.maxY - 30, width: panel.width, height: 30)
NSColor(srgbRed: 0.96, green: 0.96, blue: 0.95, alpha: 1).setFill()
NSBezierPath(roundedRect: titleBar, xRadius: 10, yRadius: 10).fill()
for index in 0..<3 {
    let colors = [red, orange, green]
    colors[index].withAlphaComponent(0.8).setFill()
    NSBezierPath(ovalIn: CGRect(
        x: titleBar.minX + 14 + CGFloat(index) * 16,
        y: titleBar.midY - 4,
        width: 8,
        height: 8
    )).fill()
}
caption("Settings", at: CGPoint(x: titleBar.minX + 70, y: titleBar.midY - 4), color: mutedInk)

let sidebar = NSRect(x: panel.minX, y: panel.minY, width: 220, height: panel.height - 30)
NSColor(srgbRed: 0.97, green: 0.97, blue: 0.96, alpha: 1).setFill()
NSBezierPath(rect: sidebar).fill()
for index in 0..<6 {
    NSColor.black.withAlphaComponent(0.12).setFill()
    NSBezierPath(roundedRect: CGRect(
        x: sidebar.minX + 22,
        y: sidebar.maxY - 55 - CGFloat(index) * 26,
        width: 130 - CGFloat(index % 2) * 20,
        height: 7
    ), xRadius: 3, yRadius: 3).fill()
}

"Capture settings".draw(
    at: CGPoint(x: panel.minX + 260, y: panel.maxY - 72),
    withAttributes: [
        .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
        .foregroundColor: ink
    ]
)

for index in 0..<4 {
    let rowY = panel.maxY - 110 - CGFloat(index) * 26
    NSColor.black.withAlphaComponent(0.12).setFill()
    NSBezierPath(roundedRect: CGRect(
        x: panel.minX + 260,
        y: rowY,
        width: 300 - CGFloat(index % 2) * 60,
        height: 7
    ), xRadius: 3, yRadius: 3).fill()
    NSColor(srgbRed: 0.82, green: 0.86, blue: 0.82, alpha: 1).setFill()
    NSBezierPath(roundedRect: CGRect(
        x: panel.maxX - 170,
        y: rowY - 3,
        width: 36,
        height: 14
    ), xRadius: 7, yRadius: 7).fill()
}

// Sketch annotations on the composition
let targetRow = NSRect(x: panel.minX + 260, y: panel.maxY - 160, width: 310, height: 46)
roughRect(targetRow, color: red, jitter: 2.4)
roughCurvedArrow(
    from: CGPoint(x: panel.minX + 190, y: panel.maxY - 92),
    to: CGPoint(x: targetRow.minX - 10, y: targetRow.midY),
    control: CGPoint(x: panel.minX + 245, y: panel.maxY - 150),
    color: blue
)
roughEllipse(
    in: NSRect(x: panel.maxX - 182, y: panel.maxY - 122, width: 60, height: 24),
    color: green,
    jitter: 1.8
)
"Fix this".draw(
    at: CGPoint(x: panel.minX + 250, y: panel.maxY - 225),
    withAttributes: [
        .font: NSFont(name: "Bradley Hand", size: 27) ?? NSFont.systemFont(ofSize: 24, weight: .semibold),
        .foregroundColor: red
    ]
)
roughMarker(
    from: CGPoint(x: panel.minX + 260, y: panel.maxY - 142),
    to: CGPoint(x: panel.minX + 500, y: panel.maxY - 142),
    color: yellow
)

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { exit(2) }
try data.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
