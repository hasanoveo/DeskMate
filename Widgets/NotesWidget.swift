import AppIntents
import Core
import DesignSystem
import SwiftUI
import WidgetKit

/// The Notes widget (plan 033, N1–N9): the most recently changed notes — all of them, or those of
/// a chosen project or tag — as rows of title and time.
struct NotesWidget: Widget {
    static let kind = "app.deskmate.widget.notes"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: NotesWidgetIntent.self, provider: NotesProvider()) { entry in
            NotesWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName(Text("Notes"))
        .description(Text("Recently changed notes: all of them, or those of a project or tag."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// The widget's settings (N2, V9).
struct NotesWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Notes"
    static let description = IntentDescription("Recently changed notes: all of them, or those of a project or tag.")

    @Parameter(title: "List") var list: NoteListEntity?

    /// The list the widget shows: all notes unless another is chosen.
    var source: WidgetNoteSource { list?.source ?? .all }
}

struct NotesEntry: TimelineEntry {
    enum Content {
        /// The app has not written a snapshot yet.
        case missing
        case list(WidgetNoteList)
    }

    let date: Date
    let content: Content
    /// The list shown: a deleted project or tag shows all notes (N9).
    var source: WidgetNoteSource = .all
    var strings = WidgetStrings(locale: .current)
    var formatting = LocalizedFormatting(locale: .current)
}

struct NotesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NotesEntry {
        NotesEntry(date: .now, content: .missing)
    }

    func snapshot(for configuration: NotesWidgetIntent, in context: Context) async -> NotesEntry {
        entry(for: configuration, family: context.family, at: .now, snapshot: WidgetEnvironment.snapshot())
    }

    func timeline(for configuration: NotesWidgetIntent, in context: Context) async -> Timeline<NotesEntry> {
        let now = Date.now
        let entry = entry(for: configuration, family: context.family, at: now, snapshot: WidgetEnvironment.snapshot())
        // "11:20" becomes "yesterday" at midnight; the app reloads the widget on every change.
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return Timeline(entries: [entry], policy: .after(midnight))
    }

    private func entry(
        for configuration: NotesWidgetIntent, family: WidgetFamily, at date: Date, snapshot: WidgetSnapshot?
    ) -> NotesEntry {
        guard let snapshot else { return NotesEntry(date: date, content: .missing) }
        let list = WidgetNoteList.make(snapshot: snapshot, source: configuration.source, limit: family.taskRows, now: date)
        return NotesEntry(
            date: date,
            content: .list(list),
            source: list.source,
            strings: WidgetStrings(locale: snapshot.locale),
            formatting: LocalizedFormatting(locale: snapshot.locale)
        )
    }
}

/// A list the Notes widget can show (N2): all notes, a project or a tag. Offered in the system's
/// "Edit Widget" window, whose words are in the Mac's language (V9).
struct NoteListEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "List"
    static let defaultQuery = NoteListQuery()

    /// `WidgetNoteSource.identifier`: "all", "project/<id>", "tag/<id>".
    let id: String
    let name: String

    var source: WidgetNoteSource { WidgetNoteSource(identifier: id) ?? .all }

    var displayRepresentation: DisplayRepresentation {
        switch source {
        case .all: DisplayRepresentation(title: "All Notes", image: .init(systemName: "note.text"))
        case .project: DisplayRepresentation(title: "\(name)", image: .init(systemName: "folder"))
        case .tag: DisplayRepresentation(title: "\(name)", image: .init(systemName: "tag"))
        }
    }

    static let all = NoteListEntity(id: WidgetNoteSource.all.identifier, name: "")

    /// Every list the snapshot knows, in the order the picker shows them.
    static func lists(in snapshot: WidgetSnapshot?) -> (projects: [NoteListEntity], tags: [NoteListEntity]) {
        let projects = snapshot?.projects.map { NoteListEntity(id: WidgetNoteSource.project($0.id).identifier, name: $0.name) } ?? []
        let tags = snapshot?.tags.map { NoteListEntity(id: WidgetNoteSource.tag($0.id).identifier, name: $0.name) } ?? []
        return (projects, tags)
    }
}

struct NoteListQuery: EntityQuery {
    /// The chosen lists that still exist; a deleted project or tag is left out, and the widget
    /// then shows all notes (N9).
    func entities(for identifiers: [NoteListEntity.ID]) async throws -> [NoteListEntity] {
        let lists = NoteListEntity.lists(in: WidgetEnvironment.snapshot())
        let known = [NoteListEntity.all] + lists.projects + lists.tags
        return identifiers.compactMap { id in known.first { $0.id == id } }
    }

    /// All notes, then the projects and the tags, each under its heading.
    func suggestedEntities() async throws -> IntentItemCollection<NoteListEntity> {
        let lists = NoteListEntity.lists(in: WidgetEnvironment.snapshot())
        var sections = [IntentItemSection(items: [IntentItem(NoteListEntity.all)])]
        if !lists.projects.isEmpty {
            sections.append(IntentItemSection("Projects", items: lists.projects.map { IntentItem($0) }))
        }
        if !lists.tags.isEmpty {
            sections.append(IntentItemSection("Tags", items: lists.tags.map { IntentItem($0) }))
        }
        return IntentItemCollection(sections: sections)
    }

    func defaultResult() async -> NoteListEntity? { .all }
}
