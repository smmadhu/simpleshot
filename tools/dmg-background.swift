// Draws the DMG installer window background for SimpleShot.
// Usage: swift tools/dmg-background.swift <out.png> <scale 1|2> <version>
// The window is 660 × 420 pt. Finder places the icons on top of this picture:
// SimpleShot.app centered at (170, 215), Applications at (490, 215) — see tools/make-dmg.sh.
// Look: cool light paper, ink text, and the app icon's blue with its viewfinder corner brackets
// framing the app (Finder shows one picture for both appearances, so it stays light).
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let scale = Double(args[2]) else {
    FileHandle.standardError.write("usage: dmg-background.swift <out.png> <scale> <version>\n".data(using: .utf8)!)
    exit(1)
}
let outPath = args[1]
let version = args[3]

let width = 660.0, height = 420.0
let appCenter = CGPoint(x: 170, y: 215)      // Finder coordinates (top-left origin)
let appsCenter = CGPoint(x: 490, y: 215)

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
// The app icon's gradient runs from a deep blue to a bright blue.
let paperTop = rgb(0xF8F9FB), paperBottom = rgb(0xEEF1F6)
let blueDeep = rgb(0x2E4FA3), blue = rgb(0x2563EB)
let ink = rgb(0x1D1F24), inkSoft = rgb(0x1D1F24, 0.58), hairline = rgb(0x1D1F24, 0.12)

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height) // 72 dpi at 1×, 144 dpi at 2×

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let context = NSGraphicsContext.current!.cgContext
// Work in top-left coordinates, like Finder.
context.translateBy(x: 0, y: height)
context.scaleBy(x: 1, y: -1)
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)

// Paper gradient.
NSGradient(starting: paperTop, ending: paperBottom)!.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)

func draw(_ text: String, font: NSFont, color: NSColor, centerX: CGFloat, top: CGFloat, kern: CGFloat = 0) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: kern]
    let string = NSAttributedString(string: text, attributes: attributes)
    let size = string.size()
    string.draw(at: NSPoint(x: centerX - size.width / 2, y: top))
}

// Wordmark and instruction.
draw("SIMPLESHOT", font: .systemFont(ofSize: 11, weight: .semibold), color: blueDeep,
     centerX: width / 2, top: 30, kern: 2.4)
draw("Drag SimpleShot into Applications", font: .systemFont(ofSize: 20, weight: .semibold), color: ink,
     centerX: width / 2, top: 50)

// Soft wells behind the two icons (icon + label fit inside).
let wellWidth = 168.0, wellHeight = 196.0
func wellRect(_ center: CGPoint) -> NSRect {
    NSRect(x: center.x - wellWidth / 2, y: center.y - 84, width: wellWidth, height: wellHeight)
}
for center in [appCenter, appsCenter] {
    let well = NSBezierPath(roundedRect: wellRect(center), xRadius: 28, yRadius: 28)
    rgb(0xFFFFFF, 0.6).setFill()
    well.fill()
    if center == appsCenter {
        hairline.setStroke()
        well.lineWidth = 1
        well.stroke()
    }
}

// Viewfinder corner brackets around the app's well, like the app icon.
let frame = wellRect(appCenter).insetBy(dx: -6, dy: -6)
let arm = 26.0
let brackets = NSBezierPath()
brackets.lineWidth = 3
brackets.lineCapStyle = .round
brackets.lineJoinStyle = .round
for (x, y, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1.0, 1.0),
                       (frame.minX, frame.maxY, 1.0, -1.0), (frame.maxX, frame.maxY, -1.0, -1.0)] {
    brackets.move(to: NSPoint(x: x, y: y + dy * arm))
    brackets.line(to: NSPoint(x: x, y: y))
    brackets.line(to: NSPoint(x: x + dx * arm, y: y))
}
blue.setStroke()
brackets.stroke()

// Blue arrow between the wells.
let arrowY = appCenter.y
let startX = appCenter.x + 104, endX = appsCenter.x - 98
let shaft = NSBezierPath()
shaft.move(to: NSPoint(x: startX, y: arrowY))
shaft.line(to: NSPoint(x: endX - 4, y: arrowY))
shaft.lineWidth = 3
shaft.lineCapStyle = .round
blue.setStroke()
shaft.stroke()
let head = NSBezierPath()
head.move(to: NSPoint(x: endX - 14, y: arrowY - 10))
head.line(to: NSPoint(x: endX, y: arrowY))
head.line(to: NSPoint(x: endX - 14, y: arrowY + 10))
head.lineWidth = 3
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.stroke()

// Footer: hairline, how to start, version.
hairline.setFill()
NSRect(x: 40, y: 356, width: width - 80, height: 1).fill()
draw("Then open SimpleShot from Applications and press ⌥⇧S anywhere to capture.",
     font: .systemFont(ofSize: 12, weight: .regular), color: inkSoft, centerX: width / 2, top: 368)
draw("v\(version)", font: .monospacedDigitSystemFont(ofSize: 10, weight: .medium), color: inkSoft,
     centerX: width / 2, top: 390)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try png.write(to: URL(fileURLWithPath: outPath))
} catch {
    FileHandle.standardError.write("could not write \(outPath): \(error)\n".data(using: .utf8)!)
    exit(1)
}
