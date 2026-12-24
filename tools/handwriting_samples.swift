import AppKit
import CoreText
import Foundation

// Generates a handwritten-font comparison sheet for annotation labels.
// Fonts live in Resources/Fonts and are loaded per-process; nothing is installed.
// Usage: swift tools/handwriting_samples.swift [out.png]   (default: local/handwriting-samples.png)

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "local/handwriting-samples.png"

let scriptDirectory = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent()
let fontDirectory = scriptDirectory
    .deletingLastPathComponent()
    .appendingPathComponent("Resources/Fonts", isDirectory: true)

let fontFiles = [
    "PatrickHand-Regular",
    "Caveat",
    "ArchitectsDaughter-Regular",
    "Handlee-Regular",
    "Virgil-Regular"
]
for name in fontFiles {
    let url = fontDirectory.appendingPathComponent("\(name).ttf")
    if !FileManager.default.fileExists(atPath: url.path) {
        FileHandle.standardError.write("Missing font: \(url.path)\n".data(using: .utf8)!)
        continue
    }
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}

let size = NSSize(width: 1600, height: 1420)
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

let ink = NSColor(srgbRed: 0.15, green: 0.17, blue: 0.21, alpha: 1)
let muted = NSColor(srgbRed: 0.40, green: 0.43, blue: 0.48, alpha: 1)
let green = NSColor(srgbRed: 0.16, green: 0.58, blue: 0.25, alpha: 1)
let orange = NSColor(srgbRed: 0.88, green: 0.52, blue: 0.05, alpha: 1)
let red = NSColor(srgbRed: 0.82, green: 0.20, blue: 0.20, alpha: 1)

"Handwritten label samples".draw(
    at: NSPoint(x: 40, y: 1352),
    withAttributes: [
        .font: NSFont.systemFont(ofSize: 30, weight: .bold),
        .foregroundColor: NSColor.white.withAlphaComponent(0.95)
    ]
)
"Same words at 20 / 14 / 12 pt — pick what stays readable small, not what looks good large. 12 pt is about the smallest we would ship."
    .draw(
        at: NSPoint(x: 42, y: 1322),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.45)
        ]
    )

func paperCard(_ rect: NSRect) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 16
    shadow.shadowOffset = NSSize(width: 0, height: -5)
    shadow.set()
    NSColor(srgbRed: 0.97, green: 0.95, blue: 0.90, alpha: 1).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSColor.black.withAlphaComponent(0.08).setStroke()
    let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
    border.lineWidth = 1
    border.stroke()
}

func rightAligned(_ text: String, atRight edge: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: .medium),
        .foregroundColor: color
    ]
    let width = (text as NSString).size(withAttributes: attributes).width
    text.draw(at: NSPoint(x: edge - width, y: y), withAttributes: attributes)
}

func draw(
    _ text: String,
    in font: NSFont,
    color: NSColor,
    at point: NSPoint,
    tracking: CGFloat = 0
) {
    var attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color
    ]
    if tracking != 0 {
        attributes[.kern] = tracking
    }
    text.draw(at: point, withAttributes: attributes)
}

struct Sample {
    let title: String
    let fontName: String
    let source: String
    let rating: String
    let ratingColor: NSColor
    let note: String
    let highlighted: Bool
}

let samples: [Sample] = [
    Sample(title: "Virgil", fontName: "Virgil", source: "Excalidraw · OFL",
           rating: "Medium", ratingColor: orange,
           note: "The actual Excalidraw hand font", highlighted: true),
    Sample(title: "Patrick Hand", fontName: "PatrickHand-Regular", source: "OFL · free",
           rating: "High", ratingColor: green,
           note: "Clean print; closest free match to Virgil", highlighted: true),
    Sample(title: "Architects Daughter", fontName: "ArchitectsDaughter-Regular", source: "OFL · free",
           rating: "High", ratingColor: green,
           note: "Architect print; clean and narrow", highlighted: true),
    Sample(title: "Chalkboard SE", fontName: "Chalkboard SE", source: "macOS system",
           rating: "High", ratingColor: green,
           note: "Rounded and very legible", highlighted: false),
    Sample(title: "Noteworthy", fontName: "Noteworthy", source: "macOS system",
           rating: "Medium", ratingColor: orange,
           note: "Print-like, a little wild", highlighted: false),
    Sample(title: "Marker Felt", fontName: "Marker Felt", source: "macOS system",
           rating: "High", ratingColor: green,
           note: "Bold marker, strong at size", highlighted: false),
    Sample(title: "Comic Sans MS", fontName: "Comic Sans MS", source: "macOS system",
           rating: "High", ratingColor: green,
           note: "Plain and familiar", highlighted: false),
    Sample(title: "Handlee", fontName: "Handlee-Regular", source: "OFL · free",
           rating: "High", ratingColor: green,
           note: "Friendly print, slightly round", highlighted: false),
    Sample(title: "Caveat", fontName: "Caveat", source: "OFL · free",
           rating: "Medium", ratingColor: orange,
           note: "Casual and compact", highlighted: false),
    Sample(title: "Bradley Hand", fontName: "Bradley Hand", source: "macOS system",
           rating: "Low", ratingColor: red,
           note: "Cursive and decorative", highlighted: false)
]

let margin: CGFloat = 40
let gap: CGFloat = 20
let cardWidth: CGFloat = 480
let cardHeight: CGFloat = 260
let rowGap: CGFloat = 18
let firstRowTop: CGFloat = 1300

for (index, sample) in samples.enumerated() {
    let column = index % 3
    let row = index / 3
    let rect = NSRect(
        x: margin + CGFloat(column) * (cardWidth + gap),
        y: firstRowTop - cardHeight - CGFloat(row) * (cardHeight + rowGap),
        width: cardWidth,
        height: cardHeight
    )
    paperCard(rect)

    if sample.highlighted {
        NSColor(srgbRed: 0.16, green: 0.58, blue: 0.25, alpha: 0.55).setStroke()
        let outline = NSBezierPath(
            roundedRect: rect.insetBy(dx: 2, dy: 2),
            xRadius: 15,
            yRadius: 15
        )
        outline.lineWidth = 2.5
        outline.stroke()
    }

    sample.title.draw(
        at: NSPoint(x: rect.minX + 24, y: rect.maxY - 28),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: ink
        ]
    )
    rightAligned(sample.source, atRight: rect.maxX - 24, y: rect.maxY - 27, size: 9.5, color: muted)

    let font20 = NSFont(name: sample.fontName, size: 20)
        ?? NSFont.systemFont(ofSize: 20, weight: .medium)
    draw("Check this area", in: font20, color: ink, at: NSPoint(x: rect.minX + 24, y: rect.minY + 196))

    let font14 = NSFont(name: sample.fontName, size: 14)
        ?? NSFont.systemFont(ofSize: 14, weight: .medium)
    draw(
        "Please check this section before sending.",
        in: font14,
        color: ink,
        at: NSPoint(x: rect.minX + 24, y: rect.minY + 152)
    )

    let font12 = NSFont(name: sample.fontName, size: 12)
        ?? NSFont.systemFont(ofSize: 12, weight: .medium)
    draw(
        "12 pt — smallest we would ship",
        in: font12,
        color: muted,
        at: NSPoint(x: rect.minX + 24, y: rect.minY + 128)
    )

    sample.note.draw(
        at: NSPoint(x: rect.minX + 24, y: rect.minY + 52),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: muted
        ]
    )

    sample.ratingColor.setFill()
    NSBezierPath(ovalIn: CGRect(x: rect.minX + 24, y: rect.minY + 24, width: 8, height: 8)).fill()
    "\(sample.rating) legibility".draw(
        at: NSPoint(x: rect.minX + 38, y: rect.minY + 22),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: sample.ratingColor
        ]
    )
}

let footer = "Green outline = my picks: Virgil for the exact Excalidraw look, Patrick Hand for the most legible free alternative, Architects Daughter for a cleaner architect print. The OFL fonts are redistributed unmodified with their licenses in Resources/Fonts."
footer.draw(
    in: NSRect(x: 40, y: 100, width: 1520, height: 45),
    withAttributes: [
        .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.62)
    ]
)

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { exit(2) }
try data.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
