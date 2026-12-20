import AppKit

// MARK: - Palette

struct PaletteColor {
    let name: String
    let color: NSColor
}

enum Palette {
    static let menuColors: [PaletteColor] = [
        PaletteColor(name: "Red", color: NSColor(srgbRed: 1.00, green: 0.27, blue: 0.23, alpha: 1)),
        PaletteColor(name: "Orange", color: NSColor(srgbRed: 1.00, green: 0.62, blue: 0.04, alpha: 1)),
        PaletteColor(name: "Yellow", color: NSColor(srgbRed: 1.00, green: 0.84, blue: 0.04, alpha: 1)),
        PaletteColor(name: "Green", color: NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1)),
        PaletteColor(name: "Blue", color: NSColor(srgbRed: 0.04, green: 0.52, blue: 1.00, alpha: 1)),
        PaletteColor(name: "White", color: NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1)),
        PaletteColor(name: "Black", color: NSColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
    ]

    static var colors: [NSColor] { menuColors.map(\.color) }

    static let lineWidths: [CGFloat] = [2.5, 4.5, 8]
    static let lineWidthNames = ["Thin", "Medium", "Thick"]
}
