import Foundation

/// Where the database file lives: `Application Support/DeskMate/DeskMate.sqlite`.
/// The base folder is asked from the system, so under App Sandbox it is inside
/// the app's container.
public enum DatabaseLocation {
    static let folderName = "DeskMate"
    static let fileName = "DeskMate.sqlite"

    public static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: folderName, directoryHint: .isDirectory)
            .appending(path: fileName, directoryHint: .notDirectory)
    }
}
