#!/usr/bin/env swift
import AppKit
import Foundation

// Draws a simple, dependency-free app icon and writes a .icns file.
// Usage: swift scripts/make_icon.swift Resources/AppIcon.icns

let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Resources/AppIcon.icns"

func drawIcon(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    rep.size = NSSize(width: size, height: size)

    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context

    let s = CGFloat(size)
    let bounds = NSRect(x: 0, y: 0, width: s, height: s)

    // macOS-style rounded tile
    let inset = s * 0.055
    let tile = bounds.insetBy(dx: inset, dy: inset)
    let radius = s * 0.225
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.10, green: 0.19, blue: 0.42, alpha: 1),
        NSColor(srgbRed: 0.14, green: 0.38, blue: 0.92, alpha: 1)
    ])
    gradient?.draw(in: tilePath, angle: -55)

    // Soft highlight in the upper-left
    NSGraphicsContext.saveGraphicsState()
    tilePath.addClip()
    if let sheen = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.16),
        NSColor.white.withAlphaComponent(0.0)
    ]) {
        sheen.draw(in: tile, angle: -90)
    }
    NSGraphicsContext.restoreGraphicsState()

    // Inner border
    NSColor.white.withAlphaComponent(0.18).setStroke()
    let border = NSBezierPath(
        roundedRect: tile.insetBy(dx: s * 0.006, dy: s * 0.006),
        xRadius: radius,
        yRadius: radius
    )
    border.lineWidth = max(1, s * 0.006)
    border.stroke()

    // Selection corner brackets
    let frame = NSRect(
        x: s * 0.255,
        y: s * 0.255,
        width: s * 0.49,
        height: s * 0.49
    )
    let arm = s * 0.12
    let lineWidth = max(2, s * 0.038)
    let brackets = NSBezierPath()
    brackets.lineWidth = lineWidth
    brackets.lineCapStyle = .round
    brackets.lineJoinStyle = .round

    // bottom-left
    brackets.move(to: NSPoint(x: frame.minX, y: frame.minY + arm))
    brackets.line(to: NSPoint(x: frame.minX, y: frame.minY))
    brackets.line(to: NSPoint(x: frame.minX + arm, y: frame.minY))
    // bottom-right
    brackets.move(to: NSPoint(x: frame.maxX - arm, y: frame.minY))
    brackets.line(to: NSPoint(x: frame.maxX, y: frame.minY))
    brackets.line(to: NSPoint(x: frame.maxX, y: frame.minY + arm))
    // top-right
    brackets.move(to: NSPoint(x: frame.maxX, y: frame.maxY - arm))
    brackets.line(to: NSPoint(x: frame.maxX, y: frame.maxY))
    brackets.line(to: NSPoint(x: frame.maxX - arm, y: frame.maxY))
    // top-left
    brackets.move(to: NSPoint(x: frame.minX + arm, y: frame.maxY))
    brackets.line(to: NSPoint(x: frame.minX, y: frame.maxY))
    brackets.line(to: NSPoint(x: frame.minX, y: frame.maxY - arm))

    NSColor.white.withAlphaComponent(0.96).setStroke()
    brackets.stroke()

    // Center focus dot
    let dotSize = s * 0.105
    let dot = NSRect(
        x: s * 0.5 - dotSize / 2,
        y: s * 0.5 - dotSize / 2,
        width: dotSize,
        height: dotSize
    )
    NSColor.white.withAlphaComponent(0.95).setFill()
    NSBezierPath(ovalIn: dot).fill()

    let innerDot = dot.insetBy(dx: dot.width * 0.38, dy: dot.height * 0.38)
    NSColor(srgbRed: 0.14, green: 0.38, blue: 0.92, alpha: 1).setFill()
    NSBezierPath(ovalIn: innerDot).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let fileManager = FileManager.default
let iconsetURL = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("SimpleShot.iconset", isDirectory: true)
try? fileManager.removeItem(at: iconsetURL)
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let variants: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (size, name) in variants {
    guard let data = drawIcon(size: size) else {
        fatalError("Could not render icon at \(size)px")
    }
    try data.write(to: iconsetURL.appendingPathComponent(name))
}

let outputURL = URL(fileURLWithPath: outputPath)
try? fileManager.removeItem(at: outputURL)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    fatalError("iconutil failed")
}

print("Wrote \(outputPath)")
