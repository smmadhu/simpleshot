import AppKit
import SwiftUI

enum ToolbarMode {
    case screenshot
    case video
    case gif
    case scroll
}

enum ToolbarAction {
    case undo
    case cancel
    case confirm
}

@MainActor
final class CaptureToolbarModel: ObservableObject {
    let mode: ToolbarMode

    @Published var tool: CaptureTool = .select
    @Published var lastShape: CaptureTool = .rectangle
    @Published var colorIndex: Int = 0
    @Published var lineWidthIndex: Int = 1
    @Published var canUndo: Bool = false
    @Published var selectionSize: CGSize = .zero
    @Published var strokeStyle: StrokeStyle = .solid
    @Published var redactionStyle: RedactionStyle = .blur
    @Published var textFontSize: CGFloat = 16
    /// Font size of the selected text annotation, if one is selected.
    @Published var selectedTextSize: CGFloat? = nil
    @Published var sketchEnabled: Bool = false

    var onAction: ((ToolbarAction) -> Void)?
    var onLayoutChange: (() -> Void)?

    init(mode: ToolbarMode) {
        self.mode = mode
    }

    var color: NSColor {
        let index = min(max(colorIndex, 0), Palette.menuColors.count - 1)
        return Palette.menuColors[index].color
    }

    var lineWidth: CGFloat {
        let index = min(max(lineWidthIndex, 0), Palette.lineWidths.count - 1)
        return Palette.lineWidths[index]
    }

    var shapeTool: CaptureTool {
        tool.isShape ? tool : lastShape
    }

    func selectShape(_ shape: CaptureTool) {
        guard shape.isShape else { return }
        tool = shape
        lastShape = shape
    }

    func cycleShape() {
        let shapes: [CaptureTool] = [.line, .rectangle, .ellipse]
        let current = shapes.firstIndex(of: shapeTool) ?? 1
        selectShape(shapes[(current + 1) % shapes.count])
    }

    func stepWidth(_ delta: Int) {
        lineWidthIndex = min(max(lineWidthIndex + delta, 0), Palette.lineWidths.count - 1)
    }

    func cycleStrokeStyle() {
        let styles = StrokeStyle.allCases
        let index = styles.firstIndex(of: strokeStyle) ?? 0
        strokeStyle = styles[(index + 1) % styles.count]
    }

    func selectRedaction(_ style: RedactionStyle) {
        redactionStyle = style
        tool = .redact
    }

    func cycleRedactionStyle() {
        let styles = RedactionStyle.allCases
        let index = styles.firstIndex(of: redactionStyle) ?? 0
        redactionStyle = styles[(index + 1) % styles.count]
    }

    func cycleTextFontSize() {
        let sizes: [CGFloat] = [14, 16, 18, 24, 32]
        let index = sizes.firstIndex(of: textFontSize) ?? 1
        textFontSize = sizes[(index + 1) % sizes.count]
    }
}

struct CaptureToolbarView: View {
    @ObservedObject var model: CaptureToolbarModel

    var body: some View {
        HStack(spacing: 2) {
            switch model.mode {
            case .screenshot:
                screenshotTools
            case .video, .gif, .scroll:
                recordingTools
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.8))
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
        .environment(\.colorScheme, .dark)
        .fixedSize(horizontal: true, vertical: false)
        .onChange(of: model.tool) { _, _ in
            model.onLayoutChange?()
        }
    }

    private var screenshotTools: some View {
        HStack(spacing: 1) {
            ToolbarIconButton(
                symbol: "cursorarrow",
                help: "Select / move (V)",
                isSelected: model.tool == .select
            ) {
                model.tool = .select
            }

            ToolbarIconButton(
                symbol: "arrow.up.right",
                help: "Arrow (A)",
                isSelected: model.tool == .arrow
            ) {
                model.tool = .arrow
            }

            ShapeMenuButton(model: model)

            ToolbarIconButton(
                symbol: "pencil.tip",
                help: "Pen (P)",
                isSelected: model.tool == .pen
            ) {
                model.tool = .pen
            }

            ToolbarIconButton(
                symbol: "highlighter",
                help: "Highlighter (H)",
                isSelected: model.tool == .highlighter
            ) {
                model.tool = .highlighter
            }

            ToolbarIconButton(
                symbol: "textformat",
                help: "Text (T)",
                isSelected: model.tool == .text
            ) {
                model.tool = .text
            }

            RedactMenuButton(model: model)

            toolbarDivider

            if model.tool == .text {
                ColorSwatches(model: model)
                TextFontSizeButton(model: model)
                SketchToggleButton(model: model)
                toolbarDivider
            } else if model.tool == .redact {
                // The redact tool's menu selects blur/pixelate/solid.
            } else if model.tool == .select, model.selectedTextSize != nil {
                ColorSwatches(model: model)
                TextFontSizeButton(model: model)
                toolbarDivider
            } else if model.tool.isDrawing {
                ColorSwatches(model: model)
                WidthCycleButton(model: model)
                StrokeStyleCycleButton(model: model)
                SketchToggleButton(model: model)
                toolbarDivider
            }

            ToolbarIconButton(
                symbol: "arrow.uturn.backward",
                help: "Undo (⌘Z)",
                isEnabled: model.canUndo
            ) {
                model.onAction?(.undo)
            }

            ToolbarIconButton(symbol: "xmark", help: "Cancel (Esc)") {
                model.onAction?(.cancel)
            }

            ConfirmButton(mode: .screenshot) {
                model.onAction?(.confirm)
            }
        }
    }

    private var recordingTools: some View {
        HStack(spacing: 6) {
            Image(systemName: recordingSymbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))

            Text(sizeLabel)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.72))
                .frame(minWidth: 74)

            toolbarDivider

            ConfirmButton(mode: model.mode) {
                model.onAction?(.confirm)
            }

            ToolbarIconButton(symbol: "xmark", help: "Cancel (Esc)") {
                model.onAction?(.cancel)
            }
        }
    }

    private var recordingSymbol: String {
        switch model.mode {
        case .gif: return "photo.stack"
        case .scroll: return "arrow.up.and.down"
        default: return "video"
        }
    }

    private var sizeLabel: String {
        guard model.selectionSize.width > 0 else { return "— × —" }
        return "\(Int(model.selectionSize.width)) × \(Int(model.selectionSize.height))"
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.13))
            .frame(width: 1, height: 18)
            .padding(.horizontal, 4)
    }
}

// MARK: - Shape menu

private struct ShapeMenuButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Menu {
            shapeItem(.line)
            shapeItem(.rectangle)
            shapeItem(.ellipse)
        } label: {
            HStack(spacing: 1) {
                Image(systemName: model.shapeTool.symbolName)
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 5, weight: .bold))
                    .opacity(0.55)
            }
            .foregroundStyle(foreground)
            .frame(width: 30, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(background)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help("Shape — line / rectangle / circle (L / R / O)")
    }

    private func shapeItem(_ shape: CaptureTool) -> some View {
        Button {
            model.selectShape(shape)
        } label: {
            Text("\(shapeGlyph(shape))  \(shape.title)")
        }
    }

    private func shapeGlyph(_ shape: CaptureTool) -> String {
        switch shape {
        case .line: return "╱"
        case .rectangle: return "▭"
        case .ellipse: return "◯"
        default: return "•"
        }
    }

    private var foreground: Color {
        if model.tool.isShape { return .white }
        return hovering ? .white : .white.opacity(0.78)
    }

    private var background: Color {
        if model.tool.isShape { return Color.accentColor.opacity(0.95) }
        return hovering ? Color.white.opacity(0.1) : .clear
    }
}

// MARK: - Sketch toggle

private struct SketchToggleButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Button {
            model.sketchEnabled.toggle()
        } label: {
            Image(systemName: "scribble")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(
                    model.sketchEnabled
                        ? Color.white
                        : (hovering ? Color.white : Color.white.opacity(0.78))
                )
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(
                            model.sketchEnabled
                                ? Color.accentColor.opacity(0.95)
                                : (hovering ? Color.white.opacity(0.1) : .clear)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Hand-drawn sketch style")
    }
}

// MARK: - Text size
private struct TextFontSizeButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Button {
            model.cycleTextFontSize()
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "textformat")
                    .font(.system(size: 10.5, weight: .medium))
                Text("\(Int(model.textFontSize))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
            }
            .foregroundStyle(.white.opacity(0.88))
            .frame(width: 42, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(hovering ? Color.white.opacity(0.1) : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Text size: \(Int(model.textFontSize)) pt — click to cycle")
    }
}

// MARK: - Redaction menu
private struct RedactMenuButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Menu {
            redactionItem(.blur)
            redactionItem(.pixelate)
            redactionItem(.solid)
        } label: {
            HStack(spacing: 1) {
                Image(systemName: model.redactionStyle.symbolName)
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 5, weight: .bold))
                    .opacity(0.55)
            }
            .foregroundStyle(foreground)
            .frame(width: 30, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(background)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help("Blur / pixelate / redact (B)")
    }

    private func redactionItem(_ style: RedactionStyle) -> some View {
        Button {
            model.selectRedaction(style)
        } label: {
            Text("\(glyph(for: style))  \(style.title)")
        }
    }

    private func glyph(for style: RedactionStyle) -> String {
        switch style {
        case .blur: return "◌"
        case .pixelate: return "▦"
        case .solid: return "■"
        }
    }

    private var foreground: Color {
        if model.tool == .redact { return .white }
        return hovering ? .white : .white.opacity(0.78)
    }

    private var background: Color {
        if model.tool == .redact { return Color.accentColor.opacity(0.95) }
        return hovering ? Color.white.opacity(0.1) : .clear
    }
}

// MARK: - Colors

private struct ColorSwatches: View {
    @ObservedObject var model: CaptureToolbarModel

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(Palette.menuColors.enumerated()), id: \.offset) { index, item in
                Button {
                    model.colorIndex = index
                } label: {
                    Circle()
                        .fill(Color(nsColor: item.color))
                        .frame(width: 15, height: 15)
                        .overlay(
                            Circle().strokeBorder(
                                model.colorIndex == index
                                    ? Color.white
                                    : Color.white.opacity(item.name == "Black" ? 0.4 : 0.22),
                                lineWidth: model.colorIndex == index ? 1.5 : 0.5
                            )
                        )
                        .frame(width: 20, height: 20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(
                                    Color.white.opacity(model.colorIndex == index ? 0.16 : 0),
                                    lineWidth: 1
                                )
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(item.name)
            }
        }
    }
}

// MARK: - Width

private struct WidthCycleButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Button {
            model.lineWidthIndex = min(
                model.lineWidthIndex + 1,
                Palette.lineWidths.count - 1
            )
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(hovering ? Color.white.opacity(0.1) : .clear)
                Capsule()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 14, height: max(2, model.lineWidth))
            }
            .frame(width: 26, height: 26)
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Stroke width: \(Palette.lineWidthNames[min(model.lineWidthIndex, 2)]) — click to cycle ( [ / ] )")
    }
}

// MARK: - Stroke style

private struct StrokeStyleCycleButton: View {
    @ObservedObject var model: CaptureToolbarModel
    @State private var hovering = false

    var body: some View {
        Button {
            model.cycleStrokeStyle()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(hovering ? Color.white.opacity(0.1) : .clear)
                glyph
            }
            .frame(width: 26, height: 26)
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Stroke style: \(model.strokeStyle.title) — click to cycle (D)")
    }

    @ViewBuilder
    private var glyph: some View {
        switch model.strokeStyle {
        case .solid:
            Capsule()
                .fill(Color.white.opacity(0.9))
                .frame(width: 14, height: 2)
        case .dashed:
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 3, height: 2)
                }
            }
        case .dotted:
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { _ in
                    Circle()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 2, height: 2)
                }
            }
        }
    }
}

// MARK: - Buttons

private struct ToolbarIconButton: View {
    let symbol: String
    let help: String
    var isSelected: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(foreground)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(background)
                )
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .help(help)
    }

    private var foreground: Color {
        if !isEnabled { return .white.opacity(0.25) }
        if isSelected { return .white }
        return hovering ? .white : .white.opacity(0.78)
    }

    private var background: Color {
        if isSelected { return Color.accentColor.opacity(0.95) }
        return hovering ? Color.white.opacity(0.1) : .clear
    }
}

private struct ConfirmButton: View {
    let mode: ToolbarMode
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 11.5, weight: .bold))
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
                if mode == .screenshot || mode == .scroll {
                    Text("↵")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .opacity(0.55)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(
                Capsule().fill(accent.opacity(hovering ? 1 : 0.92))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(helpText)
    }

    private var label: String {
        switch mode {
        case .screenshot: return "Copy"
        case .video: return "Record"
        case .gif: return "Record GIF"
        case .scroll: return "Capture"
        }
    }

    private var symbolName: String {
        switch mode {
        case .screenshot: return "checkmark"
        case .video, .gif: return "record.circle.fill"
        case .scroll: return "arrow.up.and.down"
        }
    }

    private var helpText: String {
        switch mode {
        case .screenshot: return "Copy to clipboard (Enter)"
        case .video: return "Start recording (Enter)"
        case .gif: return "Start GIF recording (Enter)"
        case .scroll: return "Start scrolling capture (Enter)"
        }
    }

    private var accent: Color {
        switch mode {
        case .video, .gif:
            return Color(red: 1, green: 0.27, blue: 0.23)
        default:
            return Color.accentColor
        }
    }
}
