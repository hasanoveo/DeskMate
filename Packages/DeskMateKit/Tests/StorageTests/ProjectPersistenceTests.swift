import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// A project made in the sidebar must still be there after the app quits and opens again
/// (plan 012, step 1). Runs on a database file on disk, the way the app keeps it.
@MainActor
@Suite struct ProjectPersistenceTests {
    let folder: URL
    let url: URL

    init() {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        url = folder.appending(path: "DeskMate.sqlite")
    }

    /// Creates an empty project the way the sidebar does, on a database opened at `url`.
    private func createProject(named name: String, in database: AppDatabase) throws -> Project {
        let editor = TaskEditor(repository: TaskRepository(database))
        return try #require(try editor.createProject(name: name, undoManager: UndoManager()))
    }

    private func projectNames(at url: URL) throws -> [String] {
        try TaskRepository(AppDatabase.onDisk(at: url)).library().projects.map(\.name)
    }

    @Test func emptyProjectIsThereAfterReopening() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let database = try AppDatabase.onDisk(at: url)
            _ = try createProject(named: "Sample project", in: database)
        }
        // The database above is released, as when the app quits.
        #expect(try projectNames(at: url) == ["Sample project"])
    }

    /// The app never closes its database: a force quit leaves the write-ahead log beside
    /// the file. A copy of the files taken while the database is open stands in for that.
    @Test func emptyProjectIsThereWhenTheAppStopsWithoutClosing() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let database = try AppDatabase.onDisk(at: url)
        _ = try createProject(named: "Sample project", in: database)

        let copyFolder = folder.appending(path: "copy", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: copyFolder, withIntermediateDirectories: true)
        for suffix in ["", "-wal"] {
            try FileManager.default.copyItem(
                at: URL(filePath: url.path + suffix),
                to: copyFolder.appending(path: "DeskMate.sqlite" + suffix)
            )
        }
        #expect(try projectNames(at: copyFolder.appending(path: "DeskMate.sqlite")) == ["Sample project"])
        _ = database
    }

    @Test func projectsMadeOverSeveralLaunchesAllStay() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["First project", "Second project"] {
            let database = try AppDatabase.onDisk(at: url)
            _ = try createProject(named: name, in: database)
        }
        #expect(Set(try projectNames(at: url)) == ["First project", "Second project"])
    }
}
