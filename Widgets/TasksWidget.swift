import AppIntents
import Core
import DesignSystem
import SwiftUI
import WidgetKit

/// The Tasks widget (plan 032, V1–V6, V13–V17): the tasks of Today or of a chosen list, as the
/// app's list rows.
struct TasksWidget: Widget {
    static let kind = "app.deskmate.widget.tasks"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: TasksWidgetIntent.self, provider: TasksProvider()) { entry in
            TasksWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName(Text("Tasks"))
        .description(Text("Today's tasks, or those of a list you choose."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// The widget's settings (V2, V9).
struct TasksWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Tasks"
    static let description = IntentDescription("Today's tasks, or those of a list you choose.")

    @Parameter(title: "List") var list: TaskListEntity?

    /// The list the widget shows: Today unless another is chosen.
    var source: WidgetTaskSource { list?.source ?? .today }
}

struct TasksEntry: TimelineEntry {
    enum Content {
        /// The app has not written a snapshot yet.
        case missing
        case list(WidgetTaskList)
    }

    let date: Date
    let content: Content
    /// The list asked for; the one shown may differ (a deleted project shows Today).
    var source: WidgetTaskSource = .today
    /// Tasks completed here and not yet applied by the app.
    var pending: Set<UUID> = []
    var strings = WidgetStrings(locale: .current)
    var formatting = LocalizedFormatting(locale: .current)
}

struct TasksProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TasksEntry {
        TasksEntry(date: .now, content: .missing)
    }

    func snapshot(for configuration: TasksWidgetIntent, in context: Context) async -> TasksEntry {
        entry(for: configuration, family: context.family, at: .now, snapshot: WidgetEnvironment.snapshot())
    }

    func timeline(for configuration: TasksWidgetIntent, in context: Context) async -> Timeline<TasksEntry> {
        let snapshot = WidgetEnvironment.snapshot()
        let now = Date.now
        // Deadlines turn overdue and days move at these moments; the rows are made again for each (V11).
        let dates = [now] + (snapshot.map { WidgetTaskList.refreshDates(snapshot: $0, after: now) } ?? [])
        let entries = dates.map { entry(for: configuration, family: context.family, at: $0, snapshot: snapshot) }
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func entry(
        for configuration: TasksWidgetIntent, family: WidgetFamily, at date: Date, snapshot: WidgetSnapshot?
    ) -> TasksEntry {
        guard let snapshot else { return TasksEntry(date: date, content: .missing) }
        let list = WidgetTaskList.make(snapshot: snapshot, source: configuration.source, limit: family.taskRows, now: date)
        return TasksEntry(
            date: date,
            content: .list(list),
            source: list.source,
            pending: WidgetEnvironment.pendingCompletions(),
            strings: WidgetStrings(locale: snapshot.locale),
            formatting: LocalizedFormatting(locale: snapshot.locale)
        )
    }
}

extension WidgetFamily {
    /// How many task rows this size shows (V13).
    var taskRows: Int {
        switch self {
        case .systemSmall: Layout.Widget.smallRows
        case .systemLarge, .systemExtraLarge: Layout.Widget.largeRows
        default: Layout.Widget.mediumRows
        }
    }
}
