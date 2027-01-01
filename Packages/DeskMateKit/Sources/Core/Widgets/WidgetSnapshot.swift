import Foundation

/// What the widgets know about the user's tasks and notes (plan 032, V12): a small copy the app
/// writes to the shared app group folder whenever something changes, and the widget extension
/// only reads. It holds raw values, not finished text, so the widget can say "tomorrow" or
/// "2 days overdue" correctly at any moment, also while the app is closed (V11).
///
/// A locked note's text is never written here (V8): only its title.
public struct WidgetSnapshot: Codable, Hashable, Sendable {
    /// The file's name in the app group folder.
    public static let fileName = "widget-snapshot.json"
    /// Raised when the format changes in a way an older widget cannot read. 2: notes carry their
    /// project and tags (plan 033, N10).
    public static let currentVersion = 2
    /// How much of a note's text after its title the copy holds (V8, D1): enough for the large widget.
    static let noteBodyLength = 1_200

    public var version: Int
    /// The language the widgets speak: the app's language setting, as a locale identifier (V11).
    public var language: String
    /// Open tasks only; the widgets never show completed ones.
    public var tasks: [TaskEntry]
    /// Projects and tags in the language's alphabetical order, for the widget's "List" setting (V2).
    public var projects: [ListName]
    public var tags: [ListName]
    /// Notes, the most recently changed first.
    public var notes: [NoteEntry]

    public struct TaskEntry: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        public var title: String
        /// `"YYYY-MM-DD"`, as in the database.
        public var day: String?
        /// `"HH:mm"`, as in the database.
        public var time: String?
        public var isHighPriority: Bool
        public var projectID: UUID?
        public var tagIDs: [UUID]
        public var createdAt: Date
    }

    public struct ListName: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        public var name: String
    }

    public struct NoteEntry: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        /// The first line without Markdown marks; empty for a note without text.
        public var title: String
        /// The text after the title as the widget shows it (`WidgetNoteText`); always empty for a
        /// locked note.
        public var body: String
        public var updatedAt: Date
        public var isLocked: Bool
        /// For the Notes widget's project and tag lists (plan 033, N2).
        public var projectID: UUID?
        public var tagIDs: [UUID]
    }

    public init(
        language: String,
        tasks: [TaskEntry] = [],
        projects: [ListName] = [],
        tags: [ListName] = [],
        notes: [NoteEntry] = []
    ) {
        version = Self.currentVersion
        self.language = language
        self.tasks = tasks
        self.projects = projects
        self.tags = tags
        self.notes = notes
    }

    /// The copy of `library` for the widgets, in `locale`'s language.
    public static func make(library: TaskLibrary, locale: Locale) -> WidgetSnapshot {
        let tasks = library.tasks.filter { !$0.isCompleted }.map { task in
            TaskEntry(
                id: task.id,
                title: task.title,
                day: task.deadline?.day.storageString,
                time: task.deadline?.time?.storageString,
                isHighPriority: task.priority == .high,
                projectID: task.projectID,
                tagIDs: (library.tagIDsByTask[task.id] ?? []).sorted { $0.uuidString < $1.uuidString },
                createdAt: task.createdAt
            )
        }
        let notes = library.sortedNotes.map { note in
            NoteEntry(
                id: note.id,
                title: note.title,
                body: note.isLocked ? "" : WidgetNoteText.body(of: note.body, maxLength: noteBodyLength),
                updatedAt: note.updatedAt,
                isLocked: note.isLocked,
                projectID: note.projectID,
                tagIDs: (library.tagIDsByNote[note.id] ?? []).sorted { $0.uuidString < $1.uuidString }
            )
        }
        return WidgetSnapshot(
            language: locale.identifier,
            tasks: tasks,
            projects: library.sortedProjects(locale: locale).map { ListName(id: $0.id, name: $0.name) },
            tags: library.sortedTags(locale: locale).map { ListName(id: $0.id, name: $0.name) },
            notes: notes
        )
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// The copy in `data`; `nil` when it cannot be read or was written in another format.
    public static func decoded(from data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == currentVersion
        else { return nil }
        return snapshot
    }

    public var locale: Locale { Locale(identifier: language) }
}

extension WidgetSnapshot.TaskEntry {
    /// The task as the task views know it, so the widgets sort and judge it with the app's own
    /// rules (`TaskViewRules`).
    var item: TaskItem {
        let deadline = day.flatMap(LocalDay.init(storageString:)).map {
            Deadline(day: $0, time: time.flatMap(TimeOfDay.init(storageString:)))
        }
        return TaskItem(
            id: id, title: title, deadline: deadline, priority: isHighPriority ? .high : .normal,
            projectID: projectID, createdAt: createdAt
        )
    }
}

/// A note's text after its title as the Note widget shows it (V18, DESIGN "Not"): without
/// Markdown marks, lists as "•", boxes as "☐" / "☑", no empty lines, no lines that are only an
/// image or a file.
public enum WidgetNoteText {
    /// How much of the text is read: a note may be a whole book (plan 019).
    static let readLength = 4_000

    public static func body(of body: String, maxLength: Int) -> String {
        let after = NoteText.textAfterTitle(of: body).prefix(readLength)
        let kept = after.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !NoteText.isAttachmentLine($0) }
            .joined(separator: "\n")
        var lines: [String] = []
        for block in MarkdownBlocks.blocks(in: kept) {
            switch block {
            case let .paragraph(runs), let .heading(_, runs), let .quote(runs):
                lines.append(runs.map(\.text).joined())
            case let .listItem(marker, level, runs):
                lines.append(String(repeating: "  ", count: level) + marker + " " + runs.map(\.text).joined())
            case let .code(code):
                lines.append(code)
            case let .webAddress(text, address):
                lines.append(text ?? address)
            case .rule, .image:
                continue
            }
        }
        let text = lines
            .flatMap { $0.split(separator: "\n", omittingEmptySubsequences: false) }
            .map { $0.trimmingCharacters(in: .whitespaces).isEmpty ? "" : String($0) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return String(text.prefix(maxLength))
    }
}
