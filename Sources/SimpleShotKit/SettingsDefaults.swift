import Foundation

/// Pure preference defaults and value normalization, shared by the settings
/// store and unit tests.
public enum SettingsDefaults {
    public static let copySound = true
    public static let includeCursor = false
    public static let videoCursor = true
    public static let videoFPS = 30
    public static let gifFPS = 10
    public static let ocrKeepLineBreaks = true
    public static let sketchEnabled = false
    public static let sketchFontName = "Patrick Hand"
    /// Stored raw value of `SketchRoughness.light` (its UI title is "Light").
    public static let sketchRoughness = "light"

    /// Resolves the save folder, migrating a custom legacy `videoFolder` while
    /// ignoring the old default Movies folder.
    public static func resolvedSaveFolder(
        stored: String?,
        legacyVideoFolder: String?
    ) -> String {
        if let stored, !stored.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return stored
        }
        if let legacy = legacyVideoFolder?.trimmingCharacters(in: .whitespacesAndNewlines),
           !legacy.isEmpty,
           legacy != SaveLocation.legacyMovieFolder {
            return legacy
        }
        return SaveLocation.defaultFolder
    }

    public static func resolvedVideoFPS(_ stored: Int?) -> Int {
        stored == 60 ? 60 : videoFPS
    }

    public static func resolvedGIFPS(_ stored: Int?) -> Int {
        stored == 15 ? 15 : gifFPS
    }
}
