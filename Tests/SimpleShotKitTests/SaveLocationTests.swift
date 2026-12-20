import Foundation
import Testing
@testable import SimpleShotKit

@Suite("SaveLocation")
struct SaveLocationTests {
    @Test func defaultFolderIsDesktop() {
        #expect(SaveLocation.defaultFolder.hasSuffix("/Desktop"))
    }

    @Test func imageFilenameUsesTimestamp() {
        let folder = NSTemporaryDirectory() + "simpleshot-kit-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: folder) }
        try? FileManager.default.createDirectory(
            atPath: folder,
            withIntermediateDirectories: true
        )

        let url = SaveLocation.imageURL(in: folder, date: Date(timeIntervalSince1970: 0))
        #expect(url.lastPathComponent.hasPrefix("SimpleShot "))
        #expect(url.pathExtension == "png")
        #expect(url.deletingLastPathComponent().path == folder)
    }

    @Test func imageFilenameAvoidsOverwrite() throws {
        let folder = NSTemporaryDirectory() + "simpleshot-kit-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: folder) }
        try FileManager.default.createDirectory(
            atPath: folder,
            withIntermediateDirectories: true
        )

        let first = SaveLocation.imageURL(in: folder, date: Date(timeIntervalSince1970: 0))
        try Data().write(to: first)
        let second = SaveLocation.imageURL(in: folder, date: Date(timeIntervalSince1970: 0))
        #expect(second.lastPathComponent.hasSuffix(" 2.png"))
        #expect(second != first)
    }

    @Test func recordingFilenameUsesTimestampAndAvoidsOverwrite() throws {
        let folder = NSTemporaryDirectory() + "simpleshot-kit-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: folder) }
        try FileManager.default.createDirectory(
            atPath: folder,
            withIntermediateDirectories: true
        )

        let first = SaveLocation.recordingURL(
            in: folder,
            fileExtension: "gif",
            date: Date(timeIntervalSince1970: 0)
        )
        #expect(first.lastPathComponent.hasPrefix("Recording "))
        #expect(first.pathExtension == "gif")
        try Data().write(to: first)
        let second = SaveLocation.recordingURL(
            in: folder,
            fileExtension: "gif",
            date: Date(timeIntervalSince1970: 0)
        )
        #expect(second.lastPathComponent.hasSuffix(" 2.gif"))
        #expect(second != first)
    }

    @Test func folderNameReturnsLastComponent() {
        let url = URL(fileURLWithPath: "/Users/example/Desktop/Recording.mp4")
        #expect(SaveLocation.folderName(of: url) == "Desktop")
    }

    @Test func displayPathAbbreviatesOnlyHomeDirectory() {
        #expect(SaveLocation.displayPath("/Users/alice/Desktop", home: "/Users/alice") == "~/Desktop")
        #expect(SaveLocation.displayPath("/Users/alice", home: "/Users/alice") == "~")
        #expect(SaveLocation.displayPath("/Users/alice/", home: "/Users/alice/") == "~/")
        // A sibling folder whose name merely starts with the home path must not
        // be abbreviated.
        #expect(SaveLocation.displayPath("/Users/alice2/Desktop", home: "/Users/alice") == "/Users/alice2/Desktop")
        #expect(SaveLocation.displayPath("/Volumes/Work/Shots", home: "/Users/alice") == "/Volumes/Work/Shots")
        #expect(SaveLocation.displayPath("/tmp/x", home: "") == "/tmp/x")
    }
}
