import Foundation

/// Everything as Markdown files, to be read in other apps (plan 006, T12): one file per
/// task and per note, in two folders. Pure data — `write(to:)` puts it on disk.
///
/// A task's file: its title as a heading, its properties as a list (dates as
/// `2026-12-05 15:00`, the same in every language), its notes as written, its checklist as
/// `- [ ]` / `- [x]`, and links to the files of its linked notes. A note's file: its text
/// as written, then its project, its tags, its people and links to its notes and its tasks.
/// The people themselves, with their mail addresses, are one file at the top (plan 029, P16).
public struct MarkdownExport: Hashable, Sendable {
    public struct File: Hashable, Sendable {
        /// Path inside the export folder, with "/" between folder and file.
        public let path: String
        public let contents: String

        public init(path: String, contents: String) {
            self.path = path
            self.contents = contents
        }
    }

    /// A file added to a note or a task (plan 016): copied into the export's files folder.
    public struct AttachmentFile: Hashable, Sendable {
        public let path: String
        public let id: UUID
    }

    /// The folders of the export; they exist also when they hold no files.
    public let folders: [String]
    public let files: [File]
    public let attachmentFiles: [AttachmentFile]

    /// - Parameter attachments: The attachments the texts may point to; those they do point to are
    ///   copied, and the links to them become relative paths (plan 016).
    public init(library: TaskLibrary, locale: Locale, timeZone: TimeZone = .current, attachments: [Attachment] = []) {
        let strings = ExportStrings(locale: locale)
        let labels = DocumentStrings(locale: locale)
        let tasksFolder = strings.tasksFolder
        let notesFolder = strings.notesFolder
        let filesFolder = strings.filesFolder

        // The attachments the texts point to, each under a name of its own.
        let referenced = AttachmentReference.ids(in: (library.notes.map(\.body) + library.tasks.map(\.notes)).joined(separator: "\n"))
        var attachmentNames: [UUID: String] = [:]
        var usedFileNames: Set<String> = []
        for attachment in attachments.sorted(by: { $0.createdAt < $1.createdAt }) where referenced.contains(attachment.id) {
            attachmentNames[attachment.id] = Self.uniqueFileName(FileName.cleaned(attachment.name) ?? strings.fileName, used: &usedFileNames)
        }
        func withFiles(_ text: String) -> String {
            Self.replacingAttachmentTargets(in: text) { id in
                attachmentNames[id].map { Self.encodedPath("../\(filesFolder)/\($0)") }
            }
        }

        // Names first, so the files can link to each other.
        var taskNames: [UUID: String] = [:]
        var used: Set<String> = []
        for task in library.tasks {
            taskNames[task.id] = Self.uniqueName(FileName.cleaned(task.title) ?? strings.taskFileName, used: &used)
        }
        var noteNames: [UUID: String] = [:]
        used = []
        for note in library.notes {
            noteNames[note.id] = Self.uniqueName(FileName.cleaned(note.title) ?? strings.noteFileName, used: &used)
        }

        // Links to notes in the texts lead to the notes' own files (plan 023).
        func withLinks(_ text: String) -> String {
            NoteReference.replacingTargets(in: withFiles(text)) { id in
                noteNames[id].map { Self.encodedPath("../\(notesFolder)/\($0).md") }
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var files: [File] = []
        for task in library.tasks {
            guard let name = taskNames[task.id] else { continue }
            var parts = ["# " + Self.oneLine(task.title)]

            var properties: [String] = []
            if let deadline = task.deadline {
                let time = deadline.time.map { " " + $0.storageString } ?? ""
                properties.append("- \(labels.deadline): \(deadline.day.storageString)\(time)")
            }
            if task.priority == .high {
                properties.append("- \(labels.priority): \(labels.high)")
            }
            if let projectID = task.projectID, let project = library.project(id: projectID) {
                properties.append("- \(labels.project): \(project.name)")
            }
            let tags = library.tags(ofTask: task.id, locale: locale)
            if !tags.isEmpty {
                properties.append("- \(labels.tags): \(tags.map(\.name).joined(separator: ", "))")
            }
            let people = library.people(ofTask: task.id, locale: locale)
            if !people.isEmpty {
                properties.append("- \(labels.people): \(people.map(\.name).joined(separator: ", "))")
            }
            if let completedAt = task.completedAt {
                properties.append("- \(labels.completed): \(LocalDay(completedAt, calendar: calendar).storageString)")
            }
            if !properties.isEmpty { parts.append(properties.joined(separator: "\n")) }

            let notes = withLinks(task.notes.trimmingCharacters(in: .whitespacesAndNewlines))
            if !notes.isEmpty { parts.append(notes) }

            let subtasks = library.subtasks(ofTask: task.id)
            if !subtasks.isEmpty {
                parts.append("## " + labels.subtasks)
                parts.append(subtasks.map { "- [\($0.isCompleted ? "x" : " ")] \(Self.oneLine($0.title))" }.joined(separator: "\n"))
            }

            let linked = library.notes(ofTask: task.id)
            if !linked.isEmpty {
                parts.append("## " + labels.linkedNotes)
                parts.append(linked.compactMap { note in
                    noteNames[note.id].map { Self.link(note.isBlank ? $0 : note.title, to: "../\(notesFolder)/\($0).md") }
                }.joined(separator: "\n"))
            }
            files.append(File(path: "\(tasksFolder)/\(name).md", contents: parts.joined(separator: "\n\n") + "\n"))
        }

        for note in library.notes {
            guard let name = noteNames[note.id] else { continue }
            var parts: [String] = []
            let body = withLinks(note.body.trimmingCharacters(in: .whitespacesAndNewlines))
            if !body.isEmpty { parts.append(body) }

            let project = note.projectID.flatMap { library.project(id: $0) }
            let tags = library.tags(ofNote: note.id, locale: locale)
            let tasks = library.tasks(ofNote: note.id)
            let linkedNotes = library.notes(linkedToNote: note.id)
            let people = library.people(ofNote: note.id, locale: locale)
            if project != nil || !tags.isEmpty || !people.isEmpty || !tasks.isEmpty || !linkedNotes.isEmpty {
                parts.append("---")
                // The same label as in a task's file (plan 012, T7).
                if let project {
                    parts.append("\(labels.project): \(project.name)")
                }
                if !tags.isEmpty {
                    parts.append("\(labels.tags): \(tags.map(\.name).joined(separator: ", "))")
                }
                if !people.isEmpty {
                    parts.append("\(labels.people): \(people.map(\.name).joined(separator: ", "))")
                }
                if !linkedNotes.isEmpty {
                    // The same label as in a task's file; the links lead to the notes' own files (plan 023).
                    parts.append(labels.linkedNotes + ":")
                    parts.append(linkedNotes.compactMap { other in
                        noteNames[other.id].map { Self.link(other.isBlank ? $0 : other.title, to: "../\(notesFolder)/\($0).md") }
                    }.joined(separator: "\n"))
                }
                if !tasks.isEmpty {
                    parts.append(strings.linkedTasks + ":")
                    parts.append(tasks.compactMap { task in
                        taskNames[task.id].map { Self.link(Self.oneLine(task.title), to: "../\(tasksFolder)/\($0).md") }
                    }.joined(separator: "\n"))
                }
            }
            files.append(File(path: "\(notesFolder)/\(name).md", contents: parts.isEmpty ? "" : parts.joined(separator: "\n\n") + "\n"))
        }

        // Everyone, alphabetically, with the mail address when there is one (P16).
        let people = library.sortedPeople(locale: locale)
        if !people.isEmpty {
            let lines = people.map { "- " + $0.name + ($0.hasEmail ? " — " + $0.email : "") }
            files.append(File(path: "\(labels.people).md", contents: "# \(labels.people)\n\n" + lines.joined(separator: "\n") + "\n"))
        }

        folders = [tasksFolder, notesFolder] + (attachmentNames.isEmpty ? [] : [filesFolder])
        self.files = files
        attachmentFiles = attachmentNames.map { AttachmentFile(path: "\(filesFolder)/\($1)", id: $0) }.sorted { $0.path < $1.path }
    }

    /// Creates `folder` — it must not exist yet — with the export's folders and files in it.
    /// `attachmentData` gives the bytes of an attachment; one it has none for is left out.
    public func write(to folder: URL, attachmentData: (UUID) throws -> Data? = { _ in nil }) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        for name in folders {
            try files.createDirectory(at: folder.appending(path: name, directoryHint: .isDirectory), withIntermediateDirectories: false)
        }
        for file in self.files {
            try Data(file.contents.utf8).write(to: folder.appending(path: file.path, directoryHint: .notDirectory))
        }
        for file in attachmentFiles {
            guard let data = try attachmentData(file.id) else { continue }
            try data.write(to: folder.appending(path: file.path, directoryHint: .notDirectory))
        }
    }

    /// `text` with each `](deskmate:<id>)` pointing where `path` says; links it has no path for stay.
    static func replacingAttachmentTargets(in text: String, path: (UUID) -> String?) -> String {
        let marker = "](\(AttachmentReference.scheme):"
        guard text.range(of: marker, options: .caseInsensitive) != nil else { return text }
        var result = ""
        var rest = text[...]
        while let range = rest.range(of: marker, options: .caseInsensitive) {
            let after = rest[range.upperBound...]
            if after.count >= 37, after.dropFirst(36).first == ")",
               let id = UUID(uuidString: String(after.prefix(36))), let target = path(id) {
                result += rest[..<range.lowerBound] + "](" + target + ")"
                rest = after.dropFirst(37)
            } else {
                result += rest[..<range.upperBound]
                rest = after
            }
        }
        return result + rest
    }

    /// Like `uniqueName`, but "name 2.png" keeps the extension last. Also names the files that go
    /// along with a mail (plan 018).
    public static func uniqueFileName(_ name: String, used: inout Set<String>) -> String {
        let ext = (name as NSString).pathExtension
        let base = ext.isEmpty ? name : (name as NSString).deletingPathExtension
        var candidate = name
        var number = 2
        while !used.insert(candidate.precomposedStringWithCanonicalMapping.lowercased()).inserted {
            candidate = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            number += 1
        }
        return candidate
    }

    // MARK: - Names and links

    /// `name`, or `name 2`, `name 3`… when it is taken. Names that differ only by case
    /// count as the same: the Mac's disk does not tell them apart.
    static func uniqueName(_ name: String, used: inout Set<String>) -> String {
        var candidate = name
        var number = 2
        while !used.insert(candidate.precomposedStringWithCanonicalMapping.lowercased()).inserted {
            candidate = "\(name) \(number)"
            number += 1
        }
        return candidate
    }

    /// A list line with a Markdown link. The path keeps its letters; only what would end
    /// the link early is encoded, so it reads well and still works with spaces in it.
    static func link(_ text: String, to path: String) -> String {
        let label = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        return "- [\(label)](\(encodedPath(path)))"
    }

    /// A path for a Markdown link: only what would end the link early is encoded.
    static func encodedPath(_ path: String) -> String {
        var target = path.replacingOccurrences(of: "%", with: "%25")
        for (character, code) in [(" ", "%20"), ("(", "%28"), (")", "%29"), ("#", "%23"), ("?", "%3F")] {
            target = target.replacingOccurrences(of: character, with: code)
        }
        return target
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}

/// Names of the files the user saves from Settings → Data, in the interface language, with
/// the day in a form that sorts: "DeskMate Backup 2026-11-27".
public enum ExportNames {
    /// The suggested name of a backup file, without its extension.
    public static func backup(on date: Date, locale: Locale, timeZone: TimeZone = .current) -> String {
        ExportStrings(locale: locale).backupName(day(date, timeZone))
    }

    /// The suggested name of an export folder.
    public static func exportFolder(on date: Date, locale: Locale, timeZone: TimeZone = .current) -> String {
        ExportStrings(locale: locale).exportFolderName(day(date, timeZone))
    }

    /// The name of a task's PDF when its title leaves nothing for a file name.
    public static func untitledTask(locale: Locale) -> String {
        ExportStrings(locale: locale).taskFileName
    }

    private static func day(_ date: Date, _ timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return LocalDay(date, calendar: calendar).storageString
    }
}

/// The export's own words in one language.
struct ExportStrings {
    let locale: Locale

    var tasksFolder: String { string("export.tasksFolder", "Tasks") }
    var notesFolder: String { string("export.notesFolder", "Notes") }
    var taskFileName: String { string("export.taskFileName", "Task") }
    var noteFileName: String { string("export.noteFileName", "Note") }
    var filesFolder: String { string("export.filesFolder", "Files") }
    var fileName: String { string("export.fileName", "File") }
    var linkedTasks: String { string("export.linkedTasks", "Linked tasks") }

    func backupName(_ day: String) -> String {
        var resource = LocalizedStringResource("export.backupName", defaultValue: "DeskMate Backup \(day)", bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }

    func exportFolderName(_ day: String) -> String {
        var resource = LocalizedStringResource("export.folderName", defaultValue: "DeskMate Export \(day)", bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }

    private func string(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
        var resource = LocalizedStringResource(key, defaultValue: defaultValue, bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }
}
