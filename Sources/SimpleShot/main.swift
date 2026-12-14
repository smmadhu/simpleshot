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
                    textRotation: .pi / 12,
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
                    textRotation: 0,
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
}

// MARK: - Entry point

FontRegistrar.registerAll()

if let exportIndex = CommandLine.arguments.firstIndex(of: "--selftest-export"),
   CommandLine.arguments.indices.contains(exportIndex + 1) {
    _ = NSApplication.shared
    SelfTest.run(path: CommandLine.arguments[exportIndex + 1])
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
