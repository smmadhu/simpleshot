import AppKit
import SwiftUI

// MARK: - Commands

enum PaletteCommand: String, CaseIterable, Identifiable {
    case screenshot
    case video
    case gif
    case ocr
    case scroll
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshot: return "Screenshot capture"
        case .video: return "Video capture"
        case .gif: return "GIF capture"
        case .ocr: return "OCR"
        case .scroll: return "Scroll capture"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .screenshot: return "viewfinder"
        case .video: return "record.circle"
        case .gif: return "photo.stack"
        case .ocr: return "text.viewfinder"
        case .scroll: return "arrow.up.and.down"
        case .settings: return "gearshape"
        }
    }

}

@MainActor
final class CommandPaletteModel: ObservableObject {
    let shortcut: String
    let commands = PaletteCommand.allCases

    @Published var query: String = "" {
        didSet {
            if oldValue != query { selectedIndex = 0 }
        }
    }
    @Published var selectedIndex: Int = 0
    @Published var isSearching: Bool = false
    @Published var focusSearchTicket: Int = 0
    @Published var blurSearchTicket: Int = 0

    var onRun: ((PaletteCommand) -> Void)?
    var onCancel: (() -> Void)?

    init(shortcut: String) {
        self.shortcut = shortcut
    }

    var filteredCommands: [PaletteCommand] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return commands }
        return commands.filter { $0.title.lowercased().contains(trimmed) }
    }

    func run(_ command: PaletteCommand) {
        onRun?(command)
    }

    func runSelected() {
        let list = filteredCommands
        guard list.indices.contains(selectedIndex) else { return }
        run(list[selectedIndex])
    }

    func moveSelection(_ delta: Int) {
        let list = filteredCommands
        guard !list.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + list.count) % list.count
    }

    /// Returns true when the palette consumed the key event.
    func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: // esc
            if !query.isEmpty {
                query = ""
                selectedIndex = 0
                isSearching = false
                blurSearchTicket += 1
            } else {
                onCancel?()
            }
            return true
        case 125: // down
            moveSelection(1)
            return true
        case 126: // up
            moveSelection(-1)
            return true
        case 36, 76: // return / keypad enter
            runSelected()
            return true
        default:
            break
        }

        if isSearching {
            // Let the focused search field handle typing and deletion.
            return false
        }

        let flags = event.modifierFlags.intersection([.command, .control, .option])
        guard flags.isEmpty else { return false }

        if event.keyCode == 51 { // delete
            if !query.isEmpty {
                query.removeLast()
                selectedIndex = 0
            }
            return true
        }

        guard let chars = event.charactersIgnoringModifiers, let char = chars.first else {
            return false
        }
        if char == "\t" || char == "/" {
            isSearching = true
            focusSearchTicket += 1
            return true
        }
        if char == " " {
            if query.isEmpty {
                // Space on an empty palette starts a search with an empty
                // query and leaves the list unfiltered.
                isSearching = true
                focusSearchTicket += 1
            } else {
                query.append(" ")
            }
            return true
        }
        if char.isLetter {
            // Keep typing in the model while the field is unfocused: moving
            // focus to the field selects its text, so the next key would
            // replace the first character instead of appending to the query.
            query.append(char)
            return true
        }
        return false
    }
}

// MARK: - View

struct ModeBarView: View {
    @ObservedObject var model: CommandPaletteModel
    @FocusState private var searchFocused: Bool

    private let paletteAccent = Color(red: 0.04, green: 0.48, blue: 0.98)

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            VStack(spacing: 0) {
                let commands = model.filteredCommands
                if commands.isEmpty {
                    Text("No matching commands")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                } else {
                    ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                        PaletteRowView(
                            model: model,
                            command: command,
                            index: index,
                            accent: paletteAccent
                        )
                    }
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)

            Spacer(minLength: 0)
            footer
        }
        .frame(width: 320, height: 204, alignment: .top)
        .background(
            ZStack {
                Color(red: 0.075, green: 0.075, blue: 0.09)
                Rectangle().fill(.ultraThinMaterial).opacity(0.35)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.focusSearchTicket) { _, _ in
            searchFocused = true
        }
        .onChange(of: model.blurSearchTicket) { _, _ in
            searchFocused = false
        }
        .onChange(of: searchFocused) { _, focused in
            model.isSearching = focused
        }
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))

            TextField("Capture, record, copy text…", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .focused($searchFocused)
                .onSubmit { model.runSelected() }

            Text(model.shortcut)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )
        }
        .padding(.horizontal, 10)
        .frame(height: 35)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
            HStack(spacing: 5) {
                Text("↑↓ move")
                Text("↵ run")
                Text("type to search")
                Spacer(minLength: 4)
                Text("esc close")
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.white.opacity(0.45))
            .padding(.horizontal, 10)
            .frame(height: 23)
        }
    }
}

private struct PaletteRowView: View {
    @ObservedObject var model: CommandPaletteModel
    let command: PaletteCommand
    let index: Int
    let accent: Color
    @State private var hovering = false

    private var isSelected: Bool { model.selectedIndex == index }

    var body: some View {
        Button {
            model.run(command)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: command.symbol)
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 17)
                Text(command.title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? .white : .white.opacity(0.88))
            .padding(.horizontal, 7)
            .frame(height: 23)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isSelected ? accent : (hovering ? Color.white.opacity(0.07) : Color.clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(command.title)
        .onHover { inside in
            hovering = inside
            if inside {
                model.selectedIndex = index
            }
        }
    }
}

final class ModeBarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - Controller

@MainActor
final class ModeBarController: NSObject, NSWindowDelegate {
    private let panel: ModeBarPanel
    private let model: CommandPaletteModel
    private var eventMonitor: Any?
    private var hasClosed = false

    private let onCommand: (PaletteCommand) -> Void
    private let onCancel: () -> Void
    private let onResign: () -> Void

    init(
        shortcut: String,
        onCommand: @escaping (PaletteCommand) -> Void,
        onCancel: @escaping () -> Void,
        onResign: @escaping () -> Void
    ) {
        self.onCommand = onCommand
        self.onCancel = onCancel
        self.onResign = onResign

        let model = CommandPaletteModel(shortcut: shortcut)
        self.model = model

        panel = ModeBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 204),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        model.onRun = { [weak self] command in
            self?.finish(command)
        }
        model.onCancel = { [weak self] in
            self?.finishCancel()
        }

        let hosting = NSHostingView(rootView: ModeBarView(model: model))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self

        panel.setContentSize(NSSize(width: 320, height: 204))
    }

    func show(near point: NSPoint) {
        let size = panel.frame.size
        let screen = CaptureService.screen(containing: point)
        let visible = screen.visibleFrame

        var origin = NSPoint(
            x: point.x - size.width / 2,
            y: point.y - size.height - 12
        )
        if origin.y < visible.minY + 8 {
            origin.y = point.y + 12
        }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        panel.setFrameOrigin(origin)

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.09
            panel.animator().alphaValue = 1
        }

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            return self.model.handleKey(event) ? nil : event
        }
    }

    func close() {
        guard !hasClosed else { return }
        hasClosed = true
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
        panel.orderOut(nil)
    }

    private func finish(_ command: PaletteCommand) {
        guard !hasClosed else { return }
        close()
        onCommand(command)
    }

    private func finishCancel() {
        guard !hasClosed else { return }
        close()
        onCancel()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !hasClosed else { return }
        // Clicking another app should leave that app frontmost; only explicit
        // cancel (Esc / shortcut toggle) restores the palette's previous app.
        close()
        onResign()
    }
}
