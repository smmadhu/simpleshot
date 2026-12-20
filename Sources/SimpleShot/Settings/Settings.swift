import AppKit
import SimpleShotKit
import Combine
import ServiceManagement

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
        static let gifFPS = "gifFPS"
        static let ocrKeepLineBreaks = "ocrKeepLineBreaks"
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
    @Published var gifFPS: Int {
        didSet { defaults.set(gifFPS, forKey: Keys.gifFPS) }
    }
    @Published var ocrKeepLineBreaks: Bool {
        didSet { defaults.set(ocrKeepLineBreaks, forKey: Keys.ocrKeepLineBreaks) }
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
        copySound = defaults.object(forKey: Keys.copySound) as? Bool ?? SettingsDefaults.copySound
        includeCursor = defaults.object(forKey: Keys.includeCursor) as? Bool ?? SettingsDefaults.includeCursor
        videoCursor = defaults.object(forKey: Keys.videoCursor) as? Bool ?? SettingsDefaults.videoCursor
        videoFPS = SettingsDefaults.resolvedVideoFPS(defaults.object(forKey: Keys.videoFPS) as? Int)
        gifFPS = SettingsDefaults.resolvedGIFPS(defaults.object(forKey: Keys.gifFPS) as? Int)
        ocrKeepLineBreaks = defaults.object(forKey: Keys.ocrKeepLineBreaks) as? Bool
            ?? SettingsDefaults.ocrKeepLineBreaks
        saveFolder = SettingsDefaults.resolvedSaveFolder(
            stored: defaults.string(forKey: Keys.saveFolder),
            legacyVideoFolder: defaults.string(forKey: Keys.legacyVideoFolder)
        )
        sketchEnabled = defaults.object(forKey: Keys.sketchEnabled) as? Bool
            ?? SettingsDefaults.sketchEnabled
        sketchFontName = SketchFont.named(
            defaults.string(forKey: Keys.sketchFontName) ?? SettingsDefaults.sketchFontName
        ).rawValue
        sketchRoughness = SketchRoughness.named(
            defaults.string(forKey: Keys.sketchRoughness) ?? SettingsDefaults.sketchRoughness
        ).rawValue

        if #available(macOS 13.0, *) {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } else {
            launchAtLogin = false
        }
    }

    private func saveShortcut() {
        defaults.set([Int(shortcut.keyCode), Int(shortcut.modifiers)], forKey: Keys.shortcut)
    }

    /// Re-read the real login-item status without re-registering it.
    func refreshLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        let enabled = SMAppService.mainApp.status == .enabled
        guard enabled != launchAtLogin else { return }
        isApplyingLaunchAtLogin = true
        launchAtLogin = enabled
        isApplyingLaunchAtLogin = false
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
