import Foundation
import Testing
@testable import SimpleShotKit

@Suite("SettingsDefaults")
struct SettingsDefaultsTests {
    @Test func storyDefaults() {
        #expect(SettingsDefaults.copySound == true)
        #expect(SettingsDefaults.includeCursor == false)
        #expect(SettingsDefaults.videoCursor == true)
        #expect(SettingsDefaults.videoFPS == 30)
        #expect(SettingsDefaults.gifFPS == 10)
        #expect(SettingsDefaults.ocrKeepLineBreaks == true)
        #expect(SettingsDefaults.sketchEnabled == false)
        #expect(SettingsDefaults.sketchFontName == "Patrick Hand")
        #expect(SettingsDefaults.sketchRoughness == "light")
    }

    @Test func saveFolderResolutionAndLegacyMigration() {
        #expect(
            SettingsDefaults.resolvedSaveFolder(stored: nil, legacyVideoFolder: nil)
                == SaveLocation.defaultFolder
        )
        // Stored preference wins over a legacy folder.
        #expect(
            SettingsDefaults.resolvedSaveFolder(
                stored: "/tmp/chosen",
                legacyVideoFolder: "/tmp/legacy"
            ) == "/tmp/chosen"
        )
        // Empty stored value falls back instead of saving to a relative path.
        #expect(
            SettingsDefaults.resolvedSaveFolder(stored: "   ", legacyVideoFolder: nil)
                == SaveLocation.defaultFolder
        )
        // A custom legacy videoFolder is migrated.
        #expect(
            SettingsDefaults.resolvedSaveFolder(
                stored: nil,
                legacyVideoFolder: "/tmp/migrated-legacy"
            ) == "/tmp/migrated-legacy"
        )
        // The old default Movies folder is not carried over.
        #expect(
            SettingsDefaults.resolvedSaveFolder(
                stored: nil,
                legacyVideoFolder: SaveLocation.legacyMovieFolder
            ) == SaveLocation.defaultFolder
        )
        #expect(
            SettingsDefaults.resolvedSaveFolder(stored: "", legacyVideoFolder: "  ")
                == SaveLocation.defaultFolder
        )
    }

    @Test func frameRatesNormalizeToSupportedValues() {
        #expect(SettingsDefaults.resolvedVideoFPS(nil) == 30)
        #expect(SettingsDefaults.resolvedVideoFPS(30) == 30)
        #expect(SettingsDefaults.resolvedVideoFPS(60) == 60)
        #expect(SettingsDefaults.resolvedVideoFPS(99) == 30)
        #expect(SettingsDefaults.resolvedGIFPS(nil) == 10)
        #expect(SettingsDefaults.resolvedGIFPS(10) == 10)
        #expect(SettingsDefaults.resolvedGIFPS(15) == 15)
        #expect(SettingsDefaults.resolvedGIFPS(30) == 10)
    }
}
