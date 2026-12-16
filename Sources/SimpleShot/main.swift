import AppKit

// MARK: - Self test

enum SelfTest {
    static func run(path: String) {
        let size = CGSize(width: 900, height: 560)
        let scale: CGFloat = 2

        guard let screen = DemoImage.desktop(size: size, scale: scale) else {
            print("Could not build demo image")
            exit(1)
        }

        let selection = CGRect(x: 120, y: 90, width: 520, height: 330)
        var annotations: [Annotation] = [
            Annotation(
                tool: .rectangle,
                points: [CGPoint(x: 60, y: 60), CGPoint(x: 280, y: 190)],
                color: Palette.colors[0],
                lineWidth: Palette.lineWidths[1]
            ),
            Annotation(
                tool: .arrow,
                points: [CGPoint(x: 110, y: 280), CGPoint(x: 430, y: 175)],
                color: Palette.colors[4],
                lineWidth: Palette.lineWidths[1]
            ),
            Annotation(
                tool: .ellipse,
                points: [CGPoint(x: 330, y: 50), CGPoint(x: 480, y: 150)],
                color: Palette.colors[3],
                lineWidth: Palette.lineWidths[1]
            ),
            Annotation(
                tool: .ellipse,
                points: [CGPoint(x: 300, y: 205), CGPoint(x: 470, y: 315)],
                color: Palette.colors[0],
                lineWidth: Palette.lineWidths[1],
                strokeStyle: .dotted
            ),
            Annotation(
                tool: .highlighter,
                points: [CGPoint(x: 70, y: 305), CGPoint(x: 250, y: 305)],
                color: Palette.colors[2],
                lineWidth: Palette.lineWidths[0]
            ),
            Annotation(
                tool: .text,
                points: [CGPoint(x: 60, y: 20)],
                color: Palette.colors[4],
                lineWidth: 1,
                text: "Text annotation",
                fontSize: 16
            )
        ]

        if let rotatedText = TextImageRenderer.makeImage(
            text: "Wrapped text annotation example",
            fontSize: 16,
            color: Palette.colors[2],
            size: CGSize(width: 180, height: 70),
            padding: NSSize(width: 8, height: 6)
        ) {
            annotations.append(
                Annotation(
                    tool: .text,
                    points: [CGPoint(x: 308, y: 206)],
                    color: Palette.colors[2],
                    lineWidth: 1,
                    text: "Wrapped text annotation example",
                    fontSize: 16,
                    textRect: CGRect(x: 300, y: 200, width: 180, height: 70),
                    textImage: rotatedText
                )
            )
        }

        if let blur = RedactionRenderer.makeImage(
            captured: screen,
            scale: scale,
            selection: selection,
            localRect: CGRect(x: 60, y: 210, width: 180, height: 80),
            style: .blur
        ) {
            annotations.append(
                Annotation(
                    tool: .redact,
                    points: [CGPoint(x: 60, y: 210), CGPoint(x: 240, y: 290)],
                    color: .black,
                    lineWidth: 1,
                    redactionStyle: .blur,
                    redactionImage: blur
                )
            )
        }

        if let pixelate = RedactionRenderer.makeImage(
            captured: screen,
            scale: scale,
            selection: selection,
            localRect: CGRect(x: 60, y: 100, width: 180, height: 80),
            style: .pixelate
        ) {
            annotations.append(
                Annotation(
                    tool: .redact,
                    points: [CGPoint(x: 60, y: 100), CGPoint(x: 240, y: 180)],
                    color: .black,
                    lineWidth: 1,
                    redactionStyle: .pixelate,
                    redactionImage: pixelate
                )
            )
        }

        annotations.append(
            Annotation(
                tool: .redact,
                points: [CGPoint(x: 420, y: 250), CGPoint(x: 505, y: 300)],
                color: .black,
                lineWidth: 1,
                redactionStyle: .solid
            )
        )

        guard let rendered = ImageExporter.render(
            captured: screen,
            scale: scale,
            selection: selection,
            annotations: annotations
        ), let data = ImageExporter.pngData(from: rendered) else {
            print("Could not render export")
            exit(2)
        }

        do {
            try data.write(to: URL(fileURLWithPath: path))
            print("Wrote \(path) (\(Int(rendered.size.width))×\(Int(rendered.size.height)))")
            exit(0)
        } catch {
            print("Write failed: \(error)")
            exit(3)
        }
    }

    static func runSketch(path: String) {
        let size = CGSize(width: 900, height: 560)
        let scale: CGFloat = 2
        guard let screen = DemoImage.desktop(size: size, scale: scale) else { exit(1) }

        let selection = CGRect(x: 100, y: 80, width: 600, height: 400)
        var annotations: [Annotation] = []

        annotations.append(
            Annotation(
                tool: .arrow,
                points: [CGPoint(x: 50, y: 70), CGPoint(x: 300, y: 130)],
                color: Palette.colors[0],
                lineWidth: 4.5,
                arrowBend: CGPoint(x: 175, y: 30),
                sketch: true,
                sketchSeed: 0xA11CE
            )
        )

        annotations.append(
            Annotation(
                tool: .rectangle,
                points: [CGPoint(x: 340, y: 50), CGPoint(x: 530, y: 180)],
                color: Palette.colors[4],
                lineWidth: 4.5,
                sketch: true,
                sketchSeed: 0xB0B
            )
        )

        annotations.append(
            Annotation(
                tool: .ellipse,
                points: [CGPoint(x: 60, y: 210), CGPoint(x: 270, y: 330)],
                color: Palette.colors[3],
                lineWidth: 4.5,
                sketch: true,
                sketchSeed: 0xC0C
            )
        )

        if let textImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 28,
            color: Palette.colors[0],
            size: CGSize(width: 180, height: 54),
            padding: NSSize(width: 8, height: 6),
            fontName: "Patrick Hand"
        ) {
            annotations.append(
                Annotation(
                    tool: .text,
                    points: [CGPoint(x: 338, y: 230)],
                    color: Palette.colors[0],
                    lineWidth: 1,
                    text: "Fix this",
                    fontSize: 28,
                    textRect: CGRect(x: 330, y: 224, width: 180, height: 54),
                    textImage: textImage,
                    fontName: "Patrick Hand"
                )
            )
        }

        annotations.append(
            Annotation(
                tool: .arrow,
                points: [CGPoint(x: 350, y: 320), CGPoint(x: 570, y: 320)],
                color: Palette.colors[4],
                lineWidth: 4.5
            )
        )

        guard let rendered = ImageExporter.render(
            captured: screen,
            scale: scale,
            selection: selection,
            annotations: annotations
        ), let data = ImageExporter.pngData(from: rendered) else {
            exit(2)
        }

        do {
            try data.write(to: URL(fileURLWithPath: path))
            print("Wrote \(path) (\(Int(rendered.size.width))×\(Int(rendered.size.height)))")
            exit(0)
        } catch {
            print("Write failed: \(error)")
            exit(3)
        }
    }
    static func runText(path: String) {
        let size = CGSize(width: 1000, height: 700)
        let scale: CGFloat = 2
        guard let screen = textTestBackground(size: size, scale: scale) else { exit(1) }
        let selection = CGRect(x: 40, y: 30, width: 920, height: 620)

        var annotations: [Annotation] = []
        var failures: [String] = []
        var passes = 0

        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            if condition {
                passes += 1
                print("PASS  \(name)\(detail.isEmpty ? "" : " — \(detail)")")
            } else {
                failures.append(name)
                print("FAIL  \(name)\(detail.isEmpty ? "" : " — \(detail)")")
            }
        }

        func addText(
            _ text: String,
            fontSize: CGFloat,
            color: NSColor,
            rect: CGRect,
            fontName: String? = nil,
            name: String
        ) {
            guard let image = TextImageRenderer.makeImage(
                text: text,
                fontSize: fontSize,
                color: color,
                size: rect.size,
                padding: TextEditorBox.textPadding,
                fontName: fontName
            ) else {
                check(name, false, "renderer returned nil")
                return
            }

            annotations.append(
                Annotation(
                    tool: .text,
                    points: [
                        CGPoint(
                            x: rect.minX + TextEditorBox.textPadding.width,
                            y: rect.minY + TextEditorBox.textPadding.height
                        )
                    ],
                    color: color,
                    lineWidth: 1,
                    text: text,
                    fontSize: fontSize,
                    textRect: rect,
                    textImage: image,
                    fontName: fontName
                )
            )

            let transparent = isTransparentCorner(image)
            check(
                name,
                transparent && image.size == rect.size,
                "\(Int(rect.width))×\(Int(rect.height)), transparent=\(transparent)"
            )
        }

        let red = NSColor(srgbRed: 0.90, green: 0.26, blue: 0.24, alpha: 1)
        let blue = NSColor(srgbRed: 0.18, green: 0.44, blue: 0.96, alpha: 1)
        let green = NSColor(srgbRed: 0.16, green: 0.64, blue: 0.38, alpha: 1)
        let orange = NSColor(srgbRed: 0.96, green: 0.47, blue: 0.08, alpha: 1)
        let ink = NSColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1)

        addText(
            "Single line 16 pt",
            fontSize: 16,
            color: blue,
            rect: CGRect(x: 20, y: 20, width: 240, height: 44),
            name: "single line, system font"
        )

        addText(
            "Two lines\nwith Shift+Return",
            fontSize: 16,
            color: ink,
            rect: CGRect(x: 20, y: 96, width: 240, height: 84),
            name: "multiline, newline"
        )

        addText(
            "This annotation wraps inside its box when the text gets long enough to need another line.",
            fontSize: 15,
            color: ink,
            rect: CGRect(x: 20, y: 196, width: 260, height: 120),
            name: "long text wrapping"
        )

        addText(
            "Fix this",
            fontSize: 28,
            color: red,
            rect: CGRect(x: 470, y: 16, width: 220, height: 58),
            fontName: "Patrick Hand",
            name: "handwriting Patrick Hand"
        )

        addText(
            "12 pt smallest",
            fontSize: 12,
            color: green,
            rect: CGRect(x: 470, y: 96, width: 220, height: 40),
            name: "small size 12 pt"
        )

        addText(
            "Large 34 pt",
            fontSize: 34,
            color: orange,
            rect: CGRect(x: 470, y: 156, width: 280, height: 72),
            name: "large size 34 pt"
        )

        addText(
            "Readability over contrast",
            fontSize: 18,
            color: ink,
            rect: CGRect(x: 40, y: 350, width: 300, height: 56),
            name: "text over striped background"
        )

        addText(
            "Handlee sample",
            fontSize: 20,
            color: blue,
            rect: CGRect(x: 40, y: 470, width: 240, height: 52),
            fontName: "Handlee",
            name: "handwriting Handlee"
        )

        // Empty input must not produce an image.
        let empty = TextImageRenderer.makeImage(
            text: "",
            fontSize: 16,
            color: .white,
            size: CGSize(width: 120, height: 40),
            padding: TextEditorBox.textPadding
        )
        check("empty text rejected", empty == nil)

        // Changing the editor's font size updates the view and its layout.
        let box = TextEditorBox(textColor: .white, fontSize: 16)
        box.textView.string = "Fix this"
        box.setFontSize(32)
        check(
            "editor font size updates",
            abs(box.fontSize - 32) < 0.01
                && abs((box.textView.font?.pointSize ?? 0) - 32) < 0.01,
            "32 pt"
        )
        box.setFontSize(14)
        check(
            "editor font size shrinks again",
            abs(box.fontSize - 14) < 0.01
                && abs((box.textView.font?.pointSize ?? 0) - 14) < 0.01,
            "14 pt"
        )

        // Different sizes must actually change the rendered pixels.
        let smallImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 14,
            color: .white,
            size: CGSize(width: 180, height: 44),
            padding: TextEditorBox.textPadding
        )
        let largeImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 32,
            color: .white,
            size: CGSize(width: 180, height: 44),
            padding: TextEditorBox.textPadding
        )
        check(
            "size change renders different pixels",
            imageData(smallImage) != nil && imageData(smallImage) != imageData(largeImage)
        )

        // Different colors must actually change the rendered pixels.
        let redImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 24,
            color: .systemRed,
            size: CGSize(width: 180, height: 44),
            padding: TextEditorBox.textPadding
        )
        let blueImage = TextImageRenderer.makeImage(
            text: "Fix this",
            fontSize: 24,
            color: .systemBlue,
            size: CGSize(width: 180, height: 44),
            padding: TextEditorBox.textPadding
        )
        check(
            "color change renders different pixels",
            imageData(redImage) != nil && imageData(redImage) != imageData(blueImage)
        )

        // Save location defaults and naming.
        let saveFolder = SaveLocation.defaultFolder
        check(
            "default save folder is Desktop",
            saveFolder.hasSuffix("/Desktop"),
            saveFolder
        )
        let imageURL = SaveLocation.imageURL(
            in: saveFolder,
            date: Date(timeIntervalSince1970: 0)
        )
        check(
            "image save filename",
            imageURL.lastPathComponent.hasPrefix("SimpleShot "),
            imageURL.lastPathComponent
        )
        check(
            "image saves next to folder",
            imageURL.deletingLastPathComponent().path == saveFolder
                && imageURL.pathExtension == "png"
        )

        // Unknown font falls back to the system font instead of failing.
        let fallback = TextImageRenderer.makeImage(
            text: "Fallback",
            fontSize: 16,
            color: .white,
            size: CGSize(width: 140, height: 40),
            padding: TextEditorBox.textPadding,
            fontName: "No Such Font"
        )
        check("unknown font falls back", fallback != nil)

        guard let rendered = ImageExporter.render(
            captured: screen,
            scale: scale,
            selection: selection,
            annotations: annotations
        ), let data = ImageExporter.pngData(from: rendered) else {
            print("FAIL  export")
            exit(2)
        }
        check("export rendered", true, "\(Int(rendered.size.width))×\(Int(rendered.size.height))")

        // Writing a saved image creates the folder and avoids overwrites.
        let tempFolder = NSTemporaryDirectory() + "simpleshot-save-test"
        try? FileManager.default.removeItem(atPath: tempFolder)
        let firstURL = SaveLocation.imageURL(
            in: tempFolder,
            date: Date(timeIntervalSince1970: 0)
        )
        do {
            try FileManager.default.createDirectory(
                atPath: tempFolder,
                withIntermediateDirectories: true
            )
            try data.write(to: firstURL)
            let secondURL = SaveLocation.imageURL(
                in: tempFolder,
                date: Date(timeIntervalSince1970: 0)
            )
            check(
                "saved image writes and avoids overwrite",
                FileManager.default.fileExists(atPath: firstURL.path)
                    && secondURL.lastPathComponent.hasSuffix(" 2.png"),
                secondURL.lastPathComponent
            )
            try? FileManager.default.removeItem(atPath: tempFolder)
        } catch {
            check("saved image writes and avoids overwrite", false, "\(error)")
        }

        do {
            try data.write(to: URL(fileURLWithPath: path))
        } catch {
            print("FAIL  write: \(error)")
            exit(3)
        }

        print("")
        print("TEXT TESTS: \(passes) passed, \(failures.count) failed")
        if !failures.isEmpty {
            print("Failed: \(failures.joined(separator: ", "))")
            exit(4)
        }
        exit(0)
    }

    private static func textTestBackground(size: CGSize, scale: CGFloat) -> CGImage? {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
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

        let canvas = NSRect(origin: .zero, size: size)
        NSGradient(colors: [
            NSColor(srgbRed: 0.05, green: 0.07, blue: 0.12, alpha: 1),
            NSColor(srgbRed: 0.09, green: 0.12, blue: 0.20, alpha: 1)
        ])?.draw(in: canvas, angle: -70)

        let bars: [(NSRect, NSColor)] = [
            (
                NSRect(x: 40, y: 240, width: 920, height: 100),
                NSColor(srgbRed: 0.16, green: 0.29, blue: 0.55, alpha: 1)
            ),
            (
                NSRect(x: 40, y: 120, width: 920, height: 100),
                NSColor(srgbRed: 0.33, green: 0.21, blue: 0.33, alpha: 1)
            )
        ]
        for (rect, color) in bars {
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }

    private static func imageData(_ image: NSImage?) -> Data? {
        guard let image,
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        return cg.dataProvider?.data as Data?
    }

    private static func isTransparentCorner(_ image: NSImage) -> Bool {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return false
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let color = rep.colorAt(x: 0, y: 0) else { return false }
        return color.alphaComponent < 0.01
    }
}

// MARK: - Entry point

FontRegistrar.registerAll()

if let exportIndex = CommandLine.arguments.firstIndex(of: "--selftest-export"),
   CommandLine.arguments.indices.contains(exportIndex + 1) {
    _ = NSApplication.shared
    SelfTest.run(path: CommandLine.arguments[exportIndex + 1])
}

if let textIndex = CommandLine.arguments.firstIndex(of: "--selftest-text"),
   CommandLine.arguments.indices.contains(textIndex + 1) {
    _ = NSApplication.shared
    SelfTest.runText(path: CommandLine.arguments[textIndex + 1])
}

if let sheetIndex = CommandLine.arguments.firstIndex(of: "--style-sheet"),
   CommandLine.arguments.indices.contains(sheetIndex + 1) {
    _ = NSApplication.shared
    exit(StyleSheetRenderer.make(path: CommandLine.arguments[sheetIndex + 1]) ? 0 : 1)
}

if let sketchIndex = CommandLine.arguments.firstIndex(of: "--selftest-sketch"),
   CommandLine.arguments.indices.contains(sketchIndex + 1) {
    _ = NSApplication.shared
    SelfTest.runSketch(path: CommandLine.arguments[sketchIndex + 1])
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
