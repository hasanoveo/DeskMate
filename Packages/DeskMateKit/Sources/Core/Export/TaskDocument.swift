import Foundation

/// What a task says when it leaves the app (plan 006, T1): the content of its PDF and of
/// the mail text, in reading order. Only what has a value is here, so the PDF and the mail
/// never show an empty part. Pure data: labels and dates are already in the chosen language.
public struct TaskDocument: Hashable, Sendable {
    /// One line of the properties block: "Deadline" — "5 December 2026, 15:00".
    public struct Property: Hashable, Sendable {
        public let label: String
        public let value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    /// One step of the checklist.
    public struct Step: Hashable, Sendable {
        public let title: String
        public let isCompleted: Bool

        public init(title: String, isCompleted: Bool) {
            self.title = title
            self.isCompleted = isCompleted
        }
    }

    /// A note linked to the task.
    public struct LinkedNote: Hashable, Sendable {
        /// The note's first line, without Markdown marks.
        public let title: String
        /// The Markdown text after the title; `nil` when only titles are shown.
        public let body: String?

        public init(title: String, body: String?) {
            self.title = title
            self.body = body
        }
    }

    /// The day the document was made, written out: "27 November 2026".
    public let createdOn: String
    public let title: String
    /// Deadline, priority, project, tags, people, completion day — each only when it has a value.
    public let properties: [Property]
    /// The task's notes (or a note's text) as Markdown, as written: images and files are still
    /// `deskmate:` links (plan 018). Empty when there are none.
    public let notes: String
    public let subtasksHeading: String
    public let subtasks: [Step]
    public let linkedNotesHeading: String
    public let linkedNotes: [LinkedNote]

    public init(
        createdOn: String,
        title: String,
        properties: [Property] = [],
        notes: String = "",
        subtasksHeading: String = "",
        subtasks: [Step] = [],
        linkedNotesHeading: String = "",
        linkedNotes: [LinkedNote] = []
    ) {
        self.createdOn = createdOn
        self.title = title
        self.properties = properties
        self.notes = notes
        self.subtasksHeading = subtasksHeading
        self.subtasks = subtasks
        self.linkedNotesHeading = linkedNotesHeading
        self.linkedNotes = linkedNotes
    }

    /// The document of a note (plans 017, 018): its title and its text after the title — the
    /// note as its reader sees it. How the note is filed (project, tags, linked tasks) stays in
    /// the app.
    public init(note: Note, locale: Locale, timeZone: TimeZone = .current, now: Date = .now) {
        let formatting = LocalizedFormatting(locale: locale, timeZone: timeZone)
        let title = note.title
        // A note that opens with an image or an address has that line as its title; the line
        // itself is still part of what the note shows.
        let firstLine = note.body.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }
        let opensWithEmbed = firstLine.map { MarkdownEmbeds.kind(of: $0.trimmingCharacters(in: .whitespaces)) != nil } ?? false
        self.init(
            createdOn: formatting.fullDate(now),
            title: AttachmentReference.replacingWithNames(in: title.isEmpty ? DocumentStrings(locale: locale).untitledNote : title),
            notes: (opensWithEmbed ? note.body : NoteText.textAfterTitle(of: note.body))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// The document of `task` as it is in `library`.
    /// - Parameters:
    ///   - linkedNotes: How much of the linked notes to show (Settings → Tasks).
    ///   - locale: The interface language: labels and dates follow it (Q10).
    public init(
        task: TaskItem,
        library: TaskLibrary,
        linkedNotes mode: LinkedNotesInExport,
        locale: Locale,
        timeZone: TimeZone = .current,
        now: Date = .now
    ) {
        let formatting = LocalizedFormatting(locale: locale, timeZone: timeZone)
        let strings = DocumentStrings(locale: locale)

        var properties: [Property] = []
        if let deadline = task.deadline {
            properties.append(Property(label: strings.deadline, value: formatting.fullDeadline(deadline)))
        }
        if task.priority == .high {
            properties.append(Property(label: strings.priority, value: strings.high))
        }
        if let projectID = task.projectID, let project = library.project(id: projectID) {
            properties.append(Property(label: strings.project, value: project.name))
        }
        let tags = library.tags(ofTask: task.id, locale: locale)
        if !tags.isEmpty {
            properties.append(Property(label: strings.tags, value: tags.map(\.name).joined(separator: ", ")))
        }
        // Names only: the mail addresses stay in the app (plan 029, P5).
        let people = library.people(ofTask: task.id, locale: locale)
        if !people.isEmpty {
            properties.append(Property(label: strings.people, value: people.map(\.name).joined(separator: ", ")))
        }
        if let completedAt = task.completedAt {
            properties.append(Property(label: strings.completed, value: formatting.fullDate(completedAt)))
        }

        // A linked note without text has nothing to show.
        let notes = mode == .none ? [] : library.notes(ofTask: task.id).filter { !$0.isBlank }
        self.init(
            createdOn: formatting.fullDate(now),
            title: task.title,
            properties: properties,
            notes: task.notes.trimmingCharacters(in: .whitespacesAndNewlines),
            subtasksHeading: strings.subtasks,
            subtasks: library.subtasks(ofTask: task.id).map { Step(title: $0.title, isCompleted: $0.isCompleted) },
            linkedNotesHeading: strings.linkedNotes,
            linkedNotes: notes.map { note in
                LinkedNote(
                    title: note.title,
                    // A locked note goes out with its title only (plan 015).
                    body: mode == .full && !note.isLocked
                        ? NoteText.textAfterTitle(of: note.body).trimmingCharacters(in: .whitespacesAndNewlines)
                        : nil
                )
            }
        )
    }

    /// The document as plain text, for the body of a mail (Q4). Nothing of Markdown is left in
    /// it (plan 018): the reader of a mail sees text, not marks.
    public var plainText: String {
        var parts: [String] = [title]
        if !properties.isEmpty {
            parts.append(properties.map { "\($0.label): \($0.value)" }.joined(separator: "\n"))
        }
        let notes = MarkdownBlocks.plainText(in: notes)
        if !notes.isEmpty {
            parts.append(notes)
        }
        if !subtasks.isEmpty {
            let lines = subtasks.map { "\($0.isCompleted ? "☑" : "☐") \($0.title)" }
            parts.append(([subtasksHeading] + lines).joined(separator: "\n"))
        }
        if !linkedNotes.isEmpty {
            if linkedNotes.contains(where: { $0.body != nil }) {
                parts.append(linkedNotesHeading)
                for note in linkedNotes {
                    let body = MarkdownBlocks.plainText(in: note.body ?? "")
                    parts.append(body.isEmpty ? note.title : "\(note.title)\n\(body)")
                }
            } else {
                parts.append(([linkedNotesHeading] + linkedNotes.map { "• \($0.title)" }).joined(separator: "\n"))
            }
        }
        return parts.joined(separator: "\n\n") + "\n"
    }

    /// Every Markdown text the document shows: the notes and the linked notes given in full.
    private var texts: [String] {
        [notes] + linkedNotes.compactMap(\.body)
    }

    /// The lines of the document that are drawn as something else than text (plan 018): images of
    /// the app and web addresses alone on a line. What `DocumentAssets` is filled for.
    public var embeds: [MarkdownEmbed.Kind] {
        texts.flatMap { MarkdownEmbeds.embeds(in: $0, analysis: MarkdownStyler.analysis(of: $0)).map(\.kind) }
    }

    /// The files the document's texts point to, each once (plan 018): they go along with a mail.
    public var files: [AttachmentReference.File] {
        var seen = Set<UUID>()
        return texts.flatMap(AttachmentReference.files(in:)).filter { seen.insert($0.id).inserted }
    }

    /// The name of the document's file, without an extension: the task's title made safe
    /// for a file name; `fallback` when nothing of the title is left.
    public func fileName(fallback: String) -> String {
        FileName.cleaned(title) ?? fallback
    }
}

/// How much of a task's linked notes its PDF and mail show (Q1).
public enum LinkedNotesInExport: String, CaseIterable, Identifiable, Sendable {
    /// Linked notes are left out.
    case none
    /// Only the notes' titles.
    case titles
    /// Each note in full.
    case full

    public var id: String { rawValue }
}

/// The document's labels in one language.
struct DocumentStrings {
    let locale: Locale

    var deadline: String { string("document.deadline", "Deadline") }
    var priority: String { string("document.priority", "Priority") }
    var high: String { string("document.priority.high", "High") }
    var project: String { string("document.project", "Project") }
    var tags: String { string("document.tags", "Tags") }
    var people: String { string("document.people", "People") }
    var completed: String { string("document.completed", "Completed") }
    var subtasks: String { string("document.subtasks", "Subtasks") }
    var linkedNotes: String { string("document.linkedNotes", "Linked notes") }
    var untitledNote: String { string("document.untitledNote", "Note") }

    private func string(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
        var resource = LocalizedStringResource(key, defaultValue: defaultValue, bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }
}
