import Foundation

/// What the widget extension and the app share besides the snapshot (plan 032, V12).
public enum WidgetShared {
    /// The `Info.plist` key that holds the app group's name, in the app and in the extension.
    public static let appGroupKey = "DeskMateAppGroup"

    /// The Darwin notification the extension posts after it queued something for the app.
    public static func changedNotification(group: String) -> String {
        "\(group).changed"
    }
}

/// Tasks completed in a widget that the app has not applied yet (V4, V12). The widget only reads
/// the user's data; a completion is a request the app carries out, as one "External Change".
///
/// Each request is an empty file named after the task, in a folder of the app group: writing one
/// is atomic, and the same task completed twice is still one request.
public struct WidgetCompletionQueue: Sendable {
    /// The queue's folder inside the app group folder.
    public static let folderName = "widget-completions"

    public let folder: URL

    /// The queue in the app group folder `groupFolder`.
    public init(groupFolder: URL) {
        folder = groupFolder.appending(path: Self.folderName, directoryHint: .isDirectory)
    }

    /// Asks the app to complete `taskID`. Called by the widget.
    public func add(_ taskID: UUID) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: file(for: taskID), options: .atomic)
    }

    /// The tasks asked for, oldest request first. Files that are not requests are removed.
    public func pending() -> [UUID] {
        let files = FileManager.default
        guard let urls = try? files.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        var requests: [(id: UUID, date: Date)] = []
        for url in urls {
            guard let id = UUID(uuidString: url.lastPathComponent) else {
                try? files.removeItem(at: url)
                continue
            }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            requests.append((id, date ?? .distantPast))
        }
        return requests.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }.map(\.id)
    }

    /// Takes the requests for `taskIDs` off the queue, once they are applied.
    public func remove(_ taskIDs: [UUID]) {
        for id in taskIDs { try? FileManager.default.removeItem(at: file(for: id)) }
    }

    /// Of `requested`, the tasks still to complete in `library`: deleted and already completed
    /// tasks are passed over without a word (V17), each task once.
    public static func toComplete(_ requested: [UUID], in library: TaskLibrary) -> [UUID] {
        var seen = Set<UUID>()
        return requested.filter { id in
            guard seen.insert(id).inserted, let task = library.task(id: id) else { return false }
            return !task.isCompleted
        }
    }

    private func file(for taskID: UUID) -> URL {
        folder.appending(path: taskID.uuidString, directoryHint: .notDirectory)
    }
}
