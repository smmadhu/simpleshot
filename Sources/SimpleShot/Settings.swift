import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement

// MARK: - Key combo

struct KeyCombo: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let `default` = KeyCombo(
        keyCode: UInt32(kVK_ANSI_S),
        modifiers: UInt32(optionKey | shiftKey)
    )

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        guard mods != 0 else { return nil }

        let keyCode = UInt32(event.keyCode)
        // Ignore bare modifier / caps lock / fn keys.
        let modifierKeys: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
        guard !modifierKeys.contains(keyCode) else { return nil }

        self.init(keyCode: keyCode, modifiers: mods)
    }

    var displayString: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += KeyCodeNames.name(for: keyCode)
        return result
    }

    /// Key equivalent + modifier flags usable by an NSMenuItem.
    var menuKeyEquivalent: (String, NSEvent.ModifierFlags) {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return (KeyCodeNames.character(for: keyCode), flags)
    }
}

enum KeyCodeNames {
    static func name(for code: UInt32) -> String {
        if let special = specialNames[Int(code)] { return special }
        if let character = characters[Int(code)] { return character.uppercased() }
        return "Key \(code)"
    }

    static func character(for code: UInt32) -> String {
        if let character = characters[Int(code)] { return character }
        return ""
    }

    private static let characters: [Int: String] = [
        kVK_ANSI_A: "a", kVK_ANSI_B: "b", kVK_ANSI_C: "c", kVK_ANSI_D: "d",
        kVK_ANSI_E: "e", kVK_ANSI_F: "f", kVK_ANSI_G: "g", kVK_ANSI_H: "h",
        kVK_ANSI_I: "i", kVK_ANSI_J: "j", kVK_ANSI_K: "k", kVK_ANSI_L: "l",
        kVK_ANSI_M: "m", kVK_ANSI_N: "n", kVK_ANSI_O: "o", kVK_ANSI_P: "p",
        kVK_ANSI_Q: "q", kVK_ANSI_R: "r", kVK_ANSI_S: "s", kVK_ANSI_T: "t",
        kVK_ANSI_U: "u", kVK_ANSI_V: "v", kVK_ANSI_W: "w", kVK_ANSI_X: "x",
        kVK_ANSI_Y: "y", kVK_ANSI_Z: "z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
        kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
        kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=",
        kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
        kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",",
        kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/", kVK_ANSI_Grave: "`",
        kVK_Space: " "
    ]

    private static let specialNames: [Int: String] = [
        kVK_Return: "↩",
        kVK_Tab: "⇥",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
        kVK_Home: "↖",
        kVK_End: "↘",
        kVK_PageUp: "⇞",
        kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
        kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"
    ]
}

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

// MARK: - Settings

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Keys {
        static let shortcut = "shortcut"
        static let copySound = "copySound"
        static let includeCursor = "includeCursor"
        static let videoCursor = "videoCursor"
        static let videoFPS = "videoFPS"
        static let saveFolder = "saveFolder"
        static let legacyVideoFolder = "videoFolder"
        static let sketchEnabled = "sketchEnabled"
        static let sketchFontName = "sketchFontName"
        static let sketchRoughness = "sketchRoughness"
    }

    @Published var shortcut: KeyCombo {
        didSet { saveShortcut() }
    }
    @Published var copySound: Bool {
        didSet { defaults.set(copySound, forKey: Keys.copySound) }
    }
    @Published var includeCursor: Bool {
        didSet { defaults.set(includeCursor, forKey: Keys.includeCursor) }
    }
    @Published var videoCursor: Bool {
        didSet { defaults.set(videoCursor, forKey: Keys.videoCursor) }
    }
    @Published var videoFPS: Int {
        didSet { defaults.set(videoFPS, forKey: Keys.videoFPS) }
    }
    @Published var saveFolder: String {
        didSet { defaults.set(saveFolder, forKey: Keys.saveFolder) }
    }
    @Published var sketchEnabled: Bool {
        didSet { defaults.set(sketchEnabled, forKey: Keys.sketchEnabled) }
    }
    @Published var sketchFontName: String {
        didSet { defaults.set(sketchFontName, forKey: Keys.sketchFontName) }
    }
    @Published var sketchRoughness: String {
        didSet { defaults.set(sketchRoughness, forKey: Keys.sketchRoughness) }
    }
    @Published var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }

    var onLaunchAtLoginError: ((String) -> Void)?
    private var isApplyingLaunchAtLogin = false
    private let defaults = UserDefaults.standard

    private init() {
        if let stored = defaults.array(forKey: Keys.shortcut) as? [Int], stored.count == 2 {
            shortcut = KeyCombo(keyCode: UInt32(stored[0]), modifiers: UInt32(stored[1]))
        } else {
            shortcut = .default
        }
        copySound = defaults.object(forKey: Keys.copySound) as? Bool ?? true
        includeCursor = defaults.object(forKey: Keys.includeCursor) as? Bool ?? false
        videoCursor = defaults.object(forKey: Keys.videoCursor) as? Bool ?? true
        videoFPS = defaults.object(forKey: Keys.videoFPS) as? Int ?? 30
        if let stored = defaults.string(forKey: Keys.saveFolder) {
            saveFolder = stored
        } else if let legacy = defaults.string(forKey: Keys.legacyVideoFolder),
                  !legacy.isEmpty,
                  legacy != SaveLocation.legacyMovieFolder {
            saveFolder = legacy
        } else {
            saveFolder = SaveLocation.defaultFolder
        }
        sketchEnabled = defaults.object(forKey: Keys.sketchEnabled) as? Bool ?? false
        sketchFontName = defaults.string(forKey: Keys.sketchFontName)
            ?? SketchFont.patrickHand.rawValue
        sketchRoughness = defaults.string(forKey: Keys.sketchRoughness)
            ?? SketchRoughness.light.rawValue

        if #available(macOS 13.0, *) {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } else {
            launchAtLogin = false
        }
    }

    private func saveShortcut() {
        defaults.set([Int(shortcut.keyCode), Int(shortcut.modifiers)], forKey: Keys.shortcut)
    }

    private func applyLaunchAtLogin() {
        guard !isApplyingLaunchAtLogin else { return }
        guard #available(macOS 13.0, *) else { return }
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            isApplyingLaunchAtLogin = true
            launchAtLogin.toggle()
            isApplyingLaunchAtLogin = false
            onLaunchAtLoginError?(
                "Couldn’t update “Launch at login”. Move SimpleShot to your Applications folder and try again.\n\n\(error.localizedDescription)"
            )
        }
    }
}
