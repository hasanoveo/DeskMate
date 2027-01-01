import AppIntents
import Core
import SwiftUI
import WidgetKit

/// The Note widget (plan 032, V7, V8, V17, V18): one note — the chosen one, or the one changed
/// last — with its title, text and when it changed.
struct NoteWidget: Widget {
    static let kind = "app.deskmate.widget.note"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: NoteWidgetIntent.self, provider: NoteProvider()) { entry in
            NoteWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName(Text("Note"))
        .description(Text("A note you choose, or the one you changed last."))
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

/// The widget's settings (V7, V9): no note chosen means the one changed last.
struct NoteWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Note"
    static let description = IntentDescription("A note you choose, or the one you changed last.")

    @Parameter(title: "Note") var note: NoteEntity?
}

struct NoteEntry: TimelineEntry {
    enum Content {
        /// The app has not written a snapshot yet.
        case missing
        /// There are no notes at all.
        case none
        case note(WidgetNoteContent)
    }

    let date: Date
    let content: Content
    var strings = WidgetStrings(locale: .current)
}

struct NoteProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NoteEntry {
        NoteEntry(date: .now, content: .missing)
    }

    func snapshot(for configuration: NoteWidgetIntent, in context: Context) async -> NoteEntry {
        entry(for: configuration, at: .now, snapshot: WidgetEnvironment.snapshot())
    }

    func timeline(for configuration: NoteWidgetIntent, in context: Context) async -> Timeline<NoteEntry> {
        let now = Date.now
        let entry = entry(for: configuration, at: now, snapshot: WidgetEnvironment.snapshot())
        // "today 11:20" becomes "yesterday" at midnight; the app reloads the widget on every change.
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return Timeline(entries: [entry], policy: .after(midnight))
    }

    private func entry(for configuration: NoteWidgetIntent, at date: Date, snapshot: WidgetSnapshot?) -> NoteEntry {
        guard let snapshot else { return NoteEntry(date: date, content: .missing) }
        let strings = WidgetStrings(locale: snapshot.locale)
        guard let note = WidgetNoteContent.make(snapshot: snapshot, noteID: configuration.note?.id, now: date) else {
            return NoteEntry(date: date, content: .none, strings: strings)
        }
        return NoteEntry(date: date, content: .note(note), strings: strings)
    }
}
