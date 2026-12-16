import Foundation

/// Default folder and file naming for saved videos and images.
enum SaveLocation {
    /// The person's `~/Desktop` folder.
    static var defaultFolder: String {
        if let desktop = FileManager.default.urls(
            for: .desktopDirectory,
            in: .userDomainMask
        ).first {
            return desktop.path
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop", isDirectory: true).path
    }

    /// Previous default used before the save folder moved to the Desktop.
    static var legacyMovieFolder: String {
        FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("SimpleShot", isDirectory: true).path
            ?? ""
    }

    /// `SimpleShot 2026-12-16 at 10.45.12.png`, avoiding overwrites.
    static func imageURL(in folder: String, date: Date = Date()) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "SimpleShot \(formatter.string(from: date))"
        let directory = URL(fileURLWithPath: folder, isDirectory: true)

        var url = directory.appendingPathComponent(base + ".png")
        var suffix = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(base) \(suffix).png")
            suffix += 1
        }
        return url
    }

    static func folderName(of url: URL) -> String {
        let name = url.deletingLastPathComponent().lastPathComponent
        return name.isEmpty ? "folder" : name
    }
}
