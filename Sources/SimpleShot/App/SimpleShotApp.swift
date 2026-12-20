import AppKit

@main
enum SimpleShotApp {
    static func main() {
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
    }
}
