import AppKit
import CoreText

/// Handwriting fonts available for sketch-style text.
///
/// `Patrick Hand`, `Virgil`, `Architects Daughter`, and `Handlee` are bundled
/// with the app under `Resources/Fonts` (SIL OFL 1.1, see `Resources/Fonts/LICENSES.md`).
/// The rest are macOS system fonts.
enum SketchFont: String, CaseIterable, Identifiable {
    case system
    case patrickHand = "Patrick Hand"
    case virgil = "Virgil"
    case architectsDaughter = "Architects Daughter"
    case handlee = "Handlee"
    case caveat = "Caveat"
    case chalkboard = "Chalkboard SE"
    case noteworthy = "Noteworthy"
    case markerFelt = "Marker Felt"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System (clean)"
        case .patrickHand: return "Patrick Hand"
        case .virgil: return "Virgil (Excalidraw)"
        case .architectsDaughter: return "Architects Daughter"
        case .handlee: return "Handlee"
        case .caveat: return "Caveat"
        case .chalkboard: return "Chalkboard SE"
        case .noteworthy: return "Noteworthy"
        case .markerFelt: return "Marker Felt"
        }
    }

    /// `nil` means use the regular system font.
    var fontName: String? {
        self == .system ? nil : rawValue
    }

    static func named(_ name: String) -> SketchFont {
        SketchFont(rawValue: name) ?? .system
    }
}

extension SketchRoughness {
    static func named(_ name: String) -> SketchRoughness {
        SketchRoughness(rawValue: name) ?? .medium
    }
}

enum FontRegistrar {
    private static var didRegister = false

    /// Registers the bundled handwriting fonts for this process only.
    static func registerAll() {
        guard !didRegister else { return }
        didRegister = true

        for directory in fontDirectories() {
            guard let urls = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            ) else { continue }

            for url in urls where url.pathExtension.lowercased() == "ttf" {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    private static func fontDirectories() -> [URL] {
        var directories: [URL] = []

        if let resource = Bundle.main.resourceURL {
            directories.append(resource.appendingPathComponent("Fonts", isDirectory: true))
        }

        // Running the SwiftPM binary directly during development.
        directories.append(
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
                .appendingPathComponent("Resources/Fonts", isDirectory: true)
        )

        return directories
    }
}
