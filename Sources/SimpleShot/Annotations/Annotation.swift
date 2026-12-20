import AppKit

enum CaptureTool: String, CaseIterable, Identifiable {
    case select
    case arrow
    case line
    case rectangle
    case ellipse
    case pen
    case highlighter
    case text
    case redact

    var id: String { rawValue }

    var isDrawing: Bool { self != .select }

    var isShape: Bool {
        self == .line || self == .rectangle || self == .ellipse
    }

    var title: String {
        switch self {
        case .select: return "Select / move"
        case .arrow: return "Arrow"
        case .line: return "Line"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Circle"
        case .pen: return "Pen"
        case .highlighter: return "Highlighter"
        case .text: return "Text"
        case .redact: return "Blur / pixelate / redact"
        }
    }

    var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .text: return "textformat"
        case .redact: return "eye.slash"
        }
    }
}

enum StrokeStyle: String, CaseIterable, Equatable {
    case solid
    case dashed
    case dotted

    var title: String {
        switch self {
        case .solid: return "Solid"
        case .dashed: return "Dashed"
        case .dotted: return "Dotted"
        }
    }
}

enum RedactionStyle: String, CaseIterable, Equatable {
    case blur
    case pixelate
    case solid

    var title: String {
        switch self {
        case .blur: return "Blur"
        case .pixelate: return "Pixelate"
        case .solid: return "Redact"
        }
    }

    var symbolName: String {
        switch self {
        case .blur: return "eye.slash"
        case .pixelate: return "square.grid.3x3"
        case .solid: return "rectangle.fill"
        }
    }
}

enum SketchRoughness: String, CaseIterable, Identifiable {
    case light
    case medium
    case heavy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .medium: return "Medium"
        case .heavy: return "Heavy"
        }
    }

    /// How far the stroke wanders off the ideal line.
    var jitterScale: CGFloat {
        switch self {
        case .light: return 0.3
        case .medium: return 1.0
        case .heavy: return 1.9
        }
    }

    /// Light draws one pass; the rougher levels double-stroke the line.
    var passes: Int {
        self == .light ? 1 : 2
    }
}

enum ArrowheadStyle: String, CaseIterable, Identifiable {
    case open
    case double
    case bar
    case dot
    case triangle
    case none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: return "Open V"
        case .double: return "Double V"
        case .bar: return "Bar"
        case .dot: return "Dot"
        case .triangle: return "Triangle"
        case .none: return "None"
        }
    }
}

struct Annotation: Identifiable {
    let id = UUID()
    var tool: CaptureTool
    /// Points in selection-local coordinates (origin = selection top-left).
    var points: [CGPoint]
    var color: NSColor
    var lineWidth: CGFloat
    var strokeStyle: StrokeStyle = .solid
    var text: String? = nil
    var fontSize: CGFloat = 16
    var textRect: CGRect = .zero
    var textImage: NSImage? = nil
    var redactionStyle: RedactionStyle = .blur
    var redactionImage: NSImage? = nil
    /// Optional midpoint the arrow/line curve passes through.
    var arrowBend: CGPoint? = nil
    var sketch: Bool = false
    var sketchRoughness: SketchRoughness = .medium
    var sketchSeed: UInt64 = 0
    var arrowhead: ArrowheadStyle = .open
    var fontName: String? = nil
}
