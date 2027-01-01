import Foundation
import os
import Storage
import SwiftUI

/// Opens the local database at launch.
enum DatabaseBootstrap {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "database")

    /// The opened database, or `nil` when it could not be opened (the reason is logged).
    static func open() -> AppDatabase? {
        do {
            return try AppDatabase.onDisk(at: DatabaseLocation.defaultURL())
        } catch {
            logger.error("Opening the database failed: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }
}

extension EnvironmentValues {
    /// The app database; `nil` when it could not be opened.
    @Entry var appDatabase: AppDatabase? = nil
}
