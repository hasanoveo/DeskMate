import Foundation

/// Which tasks a Tasks widget shows (V2): its "List" setting.
public enum WidgetTaskSource: Hashable, Sendable {
    case today
    case upcoming
    case project(UUID)
    case tag(UUID)

    var view: TaskView {
        switch self {
        case .today: .today
        case .upcoming: .upcoming
        case let .project(id): .project(id)
        case let .tag(id): .tag(id)
        }
    }
}

/// One row of a Tasks widget (V3): the title, "!" for high priority and the deadline in words.
public struct WidgetTaskRow: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let isHighPriority: Bool
    /// "2 days overdue", "15:00", "tomorrow 15:00"; `nil` when the row shows no date.
    public let deadline: String?
    /// The deadline's color; `nil` with no deadline text.
    public let status: DeadlineStatus?
}

/// What a Tasks widget shows at one moment (V2, V3, V6, V13, V15, V17).
public struct WidgetTaskList: Hashable, Sendable {
    /// The list actually shown: a deleted project or tag falls back to Today (V17).
    public let source: WidgetTaskSource
    /// The project's or tag's name; `nil` for Today and Upcoming, which the widget names itself.
    public let name: String?
    public let rows: [WidgetTaskRow]
    /// The tasks that did not fit: "and N more" (V6).
    public let moreCount: Int
    /// All tasks of the list; the small widget shows it next to the name (V13).
    public let totalCount: Int

    /// The list `source` of `snapshot` at `now`, at most `limit` rows.
    public static func make(
        snapshot: WidgetSnapshot, source: WidgetTaskSource, limit: Int, now: Date, timeZone: TimeZone = .current
    ) -> WidgetTaskList {
        let source = snapshot.resolved(source)
        let rules = TaskViewRules(timeZone: timeZone)
        let formatting = LocalizedFormatting(locale: snapshot.locale, timeZone: timeZone)
        let entries = Dictionary(uniqueKeysWithValues: snapshot.tasks.map { ($0.id, $0) })
        let tagIDs = entries.mapValues { Set($0.tagIDs) }
        let tasks = rules.tasks(snapshot.tasks.map(\.item), in: source.view, now: now, tagIDsByTask: tagIDs)
        let today = rules.today(at: now)
        let rows = tasks.prefix(max(limit, 0)).map { task in
            var text: String?
            var status: DeadlineStatus?
            if let deadline = task.deadline {
                if source == .today, deadline.day == today {
                    // The list is today's: the day goes without saying, only a time is shown.
                    text = deadline.time.map(formatting.time)
                } else {
                    text = formatting.deadline(deadline, now: now)
                }
                status = text == nil ? nil : rules.status(of: deadline, now: now)
            }
            return WidgetTaskRow(
                id: task.id, title: task.title, isHighPriority: task.priority == .high, deadline: text, status: status
            )
        }
        let name: String? = switch source {
        case .today, .upcoming: nil
        case let .project(id): snapshot.projects.first { $0.id == id }?.name
        case let .tag(id): snapshot.tags.first { $0.id == id }?.name
        }
        return WidgetTaskList(
            source: source, name: name, rows: Array(rows), moreCount: max(tasks.count - rows.count, 0),
            totalCount: tasks.count
        )
    }

    /// When the widget must draw again by itself, after `now` (V11): at each open task's
    /// deadline (it turns overdue) and at midnight (today and tomorrow move). At most `limit`.
    public static func refreshDates(
        snapshot: WidgetSnapshot, after now: Date, limit: Int = 30, timeZone: TimeZone = .current
    ) -> [Date] {
        let rules = TaskViewRules(timeZone: timeZone)
        let midnight = rules.today(at: now).adding(days: 1).startDate(in: rules.calendar)
        let deadlines = snapshot.tasks.compactMap { $0.item.deadline?.dueDate(in: rules.calendar) }
            .filter { $0 > now && $0 < midnight }
        return Array(Set(deadlines + [midnight]).sorted().prefix(limit))
    }
}

/// What a Note widget shows (V7, V8, V17, V18).
public struct WidgetNoteContent: Hashable, Sendable {
    public let id: UUID
    /// Empty for a note without text: the widget says "New note".
    public let title: String
    /// Empty for a locked note.
    public let body: String
    public let isLocked: Bool
    /// When it last changed, as in the note's list row: "11:20", "yesterday", "5 Dec".
    public let moment: String

    /// The note `noteID` of `snapshot`, or the most recently changed one when it is not chosen
    /// or was deleted (V17); `nil` when there are no notes.
    public static func make(
        snapshot: WidgetSnapshot, noteID: UUID?, now: Date, timeZone: TimeZone = .current
    ) -> WidgetNoteContent? {
        let chosen = noteID.flatMap { id in snapshot.notes.first { $0.id == id } }
        guard let note = chosen ?? snapshot.notes.first else { return nil }
        let formatting = LocalizedFormatting(locale: snapshot.locale, timeZone: timeZone)
        return WidgetNoteContent(
            id: note.id,
            title: note.title,
            body: note.isLocked ? "" : note.body,
            isLocked: note.isLocked,
            moment: formatting.noteMoment(note.updatedAt, now: now)
        )
    }
}

/// Which notes a Notes widget shows (plan 033, N2): its "List" setting.
public enum WidgetNoteSource: Hashable, Sendable {
    case all
    case project(UUID)
    case tag(UUID)
}

/// One row of a Notes widget (N3): the title, the lock and when the note last changed.
public struct WidgetNoteRow: Hashable, Sendable, Identifiable {
    public let id: UUID
    /// Empty for a note without text: the widget says "New note".
    public let title: String
    public let isLocked: Bool
    /// "11:20", "yesterday", "5 Dec", as in the note's list row (N6).
    public let moment: String
}

/// What a Notes widget shows at one moment (N2, N3, N5, N9).
public struct WidgetNoteList: Hashable, Sendable {
    /// The list actually shown: a deleted project or tag falls back to all notes (N9).
    public let source: WidgetNoteSource
    /// The project's or tag's name; `nil` for all notes, which the widget names itself.
    public let name: String?
    public let rows: [WidgetNoteRow]
    /// The notes that did not fit: "and N more".
    public let moreCount: Int
    /// All notes of the list; the small widget shows it next to the name.
    public let totalCount: Int

    /// The list `source` of `snapshot` at `now`, most recently changed first, at most `limit` rows.
    public static func make(
        snapshot: WidgetSnapshot, source: WidgetNoteSource, limit: Int, now: Date, timeZone: TimeZone = .current
    ) -> WidgetNoteList {
        let source = snapshot.resolved(source)
        let formatting = LocalizedFormatting(locale: snapshot.locale, timeZone: timeZone)
        let notes = snapshot.notes.filter { note in
            switch source {
            case .all: true
            case let .project(id): note.projectID == id
            case let .tag(id): note.tagIDs.contains(id)
            }
        }
        let rows = notes.prefix(max(limit, 0)).map { note in
            WidgetNoteRow(
                id: note.id, title: note.title, isLocked: note.isLocked,
                moment: formatting.noteMoment(note.updatedAt, now: now)
            )
        }
        let name: String? = switch source {
        case .all: nil
        case let .project(id): snapshot.projects.first { $0.id == id }?.name
        case let .tag(id): snapshot.tags.first { $0.id == id }?.name
        }
        return WidgetNoteList(
            source: source, name: name, rows: Array(rows), moreCount: max(notes.count - rows.count, 0),
            totalCount: notes.count
        )
    }
}

extension WidgetSnapshot {
    /// `source`, or Today when its project or tag no longer exists (V17).
    func resolved(_ source: WidgetTaskSource) -> WidgetTaskSource {
        switch source {
        case .today, .upcoming: source
        case let .project(id): projects.contains { $0.id == id } ? source : .today
        case let .tag(id): tags.contains { $0.id == id } ? source : .today
        }
    }

    /// `source`, or all notes when its project or tag no longer exists (N9).
    func resolved(_ source: WidgetNoteSource) -> WidgetNoteSource {
        switch source {
        case .all: source
        case let .project(id): projects.contains { $0.id == id } ? source : .all
        case let .tag(id): tags.contains { $0.id == id } ? source : .all
        }
    }
}
