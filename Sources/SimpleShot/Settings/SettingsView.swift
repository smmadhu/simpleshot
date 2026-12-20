import AppKit
import SimpleShotKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section {
                LabeledContent("Capture shortcut") {
                    ShortcutRecorder(combo: $store.shortcut)
                        .frame(width: 160, height: 28)
                }
            } header: {
                Text("Shortcut")
            } footer: {
                Text("Press the shortcut anywhere to show the command palette.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Screenshot") {
                Toggle("Play a sound when copied", isOn: $store.copySound)
                Toggle("Include the mouse cursor", isOn: $store.includeCursor)
            }

            Section("Style") {
                Toggle("Hand-drawn sketch style", isOn: $store.sketchEnabled)
                Picker("Handwriting", selection: $store.sketchFontName) {
                    ForEach(SketchFont.allCases) { font in
                        Text(font.title).tag(font.rawValue)
                    }
                }
                .disabled(!store.sketchEnabled)
                Picker("Roughness", selection: $store.sketchRoughness) {
                    ForEach(SketchRoughness.allCases) { level in
                        Text(level.title).tag(level.rawValue)
                    }
                }
                .disabled(!store.sketchEnabled)
                Text("Rough strokes, open arrowheads, and a handwritten font for new annotations.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("OCR") {
                Toggle("Keep line breaks when copying text", isOn: $store.ocrKeepLineBreaks)
                Text("Turn off to join recognized lines and code payloads with spaces.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Video") {
                Picker("Frame rate", selection: $store.videoFPS) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                Toggle("Include the mouse cursor", isOn: $store.videoCursor)
                Picker("GIF frame rate", selection: $store.gifFPS) {
                    Text("10 fps").tag(10)
                    Text("15 fps").tag(15)
                }
            }

            Section("Saving") {
                LabeledContent("Save videos and images to") {
                    HStack(spacing: 8) {
                        Text(displayPath)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 220, alignment: .trailing)
                        Button("Choose…") {
                            chooseFolder()
                        }
                    }
                }
                Text("Recordings and images saved with ⌘S go here. Defaults to Desktop.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Launch SimpleShot at login", isOn: $store.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 600)
    }

    private var displayPath: String {
        SaveLocation.displayPath(
            store.saveFolder,
            home: FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: store.saveFolder, isDirectory: true)
        panel.prompt = "Choose"

        if panel.runModal() == .OK, let url = panel.url {
            store.saveFolder = url.path
        }
    }
}

// MARK: - Shortcut recorder

struct ShortcutRecorder: NSViewRepresentable {
    @Binding var combo: KeyCombo

    func makeNSView(context: Context) -> ShortcutRecorderNSView {
        let view = ShortcutRecorderNSView()
        view.combo = combo
        view.onChange = { newCombo in
            combo = newCombo
        }
        return view
    }

    func updateNSView(_ nsView: ShortcutRecorderNSView, context: Context) {
        if nsView.combo != combo {
            nsView.combo = combo
        }
    }
}

final class ShortcutRecorderNSView: NSView {
    var combo: KeyCombo = .default {
        didSet { needsDisplay = true }
    }
    var onChange: ((KeyCombo) -> Void)?

    private var isRecording = false {
        didSet {
            needsDisplay = true
            if isRecording { sawKeyWhileRecording = false }
        }
    }
    private var wantsFocus = false
    private var sawKeyWhileRecording = false

    override var intrinsicContentSize: NSSize {
        NSSize(width: 154, height: 28)
    }

    override var acceptsFirstResponder: Bool { wantsFocus }
    override var needsPanelToBecomeKey: Bool { true }

    override func becomeFirstResponder() -> Bool {
        wantsFocus = false
        return true
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return true
    }

    override func mouseDown(with event: NSEvent) {
        wantsFocus = true
        window?.makeFirstResponder(self)
        isRecording = true
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        sawKeyWhileRecording = true

        if event.keyCode == 53 { // esc
            window?.makeFirstResponder(nil)
            return
        }

        guard let newCombo = KeyCombo(event: event) else {
            NSSound.beep()
            sawKeyWhileRecording = false
            return
        }

        combo = newCombo
        onChange?(newCombo)
        window?.makeFirstResponder(nil)
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }
        // A real bare-modifier press is delivered as flagsChanged rather
        // than keyDown. Beep once when the modifier chord ends without a
        // non-modifier key, while staying in recording mode. Ignore Caps
        // Lock/Fn in the modifier check so they don't suppress rejection.
        let modifiers = event.modifierFlags.intersection([
            .command, .option, .control, .shift
        ])
        if modifiers.isEmpty, !sawKeyWhileRecording {
            NSSound.beep()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)

        NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
        path.fill()

        if isRecording {
            NSColor.controlAccentColor.setStroke()
        } else {
            NSColor.white.withAlphaComponent(0.16).setStroke()
        }
        path.lineWidth = 1
        path.stroke()

        let text = isRecording ? "Press shortcut…" : combo.displayString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: isRecording
                ? NSColor.white
                : NSColor.white.withAlphaComponent(0.9)
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(
            at: CGPoint(
                x: bounds.midX - size.width / 2,
                y: bounds.midY - size.height / 2
            ),
            withAttributes: attributes
        )
    }
}
