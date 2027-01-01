import Core
import DesignSystem
import SwiftUI
import WidgetKit

/// What the Tasks widget draws (plan 032; DESIGN.md §13 "Screen layout"): the list's name, then rows as in
/// the app's list — circle · "!" · title · deadline. Small shows only circles and titles.
struct TasksWidgetView: View {
    let entry: TasksEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        TasksWidgetContent(entry: entry, family: family)
            // A click beside the rows opens the list; the small widget has only this link (V5, V14).
            .widgetURL(WidgetEnvironment.url(.list(entry.source)))
    }
}

/// The widget's content for one size; apart from `TasksWidgetView` so it can be drawn outside
/// WidgetKit, at each size, for checking.
struct TasksWidgetContent: View {
    let entry: TasksEntry
    let family: WidgetFamily

    private var isSmall: Bool { family == .systemSmall }

    var body: some View {
        switch entry.content {
        case .missing:
            centered(entry.strings.openApp)
        case let .list(list):
            VStack(alignment: .leading, spacing: Layout.Widget.headerSpacing) {
                header(list)
                if list.rows.isEmpty {
                    centered(entry.strings.empty(list.source))
                } else {
                    VStack(alignment: .leading, spacing: Layout.Widget.rowSpacing) {
                        ForEach(list.rows) { row in
                            TaskWidgetRow(row: row, isDone: entry.pending.contains(row.id), isSmall: isSmall, strings: entry.strings)
                        }
                        if list.moreCount > 0 {
                            Text(verbatim: entry.strings.more(list.moreCount))
                                .font(Typography.small)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func header(_ list: WidgetTaskList) -> some View {
        HStack(spacing: Layout.Widget.rowItemSpacing) {
            listName(list)
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if isSmall {
                let open = list.totalCount - list.rows.filter { entry.pending.contains($0.id) }.count
                if open > 0 {
                    Text(verbatim: entry.formatting.number(open))
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                }
            } else {
                Link(destination: WidgetEnvironment.url(.newTask(list.source))) {
                    Image(systemName: "plus")
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityLabel(Text(verbatim: entry.strings.newTask))
                }
                .help(Text(verbatim: entry.strings.newTask))
            }
        }
    }

    @ViewBuilder private func listName(_ list: WidgetTaskList) -> some View {
        switch list.source {
        case .today, .upcoming:
            Text(verbatim: entry.strings.listName(list.source) ?? "")
        case .project:
            Label { Text(verbatim: list.name ?? "") } icon: { Image(systemName: "folder") }
        case .tag:
            Label { Text(verbatim: list.name ?? "") } icon: { Image(systemName: "tag") }
        }
    }

    private func centered(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Typography.secondary)
            .foregroundStyle(Palette.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One task row (V3, V16): circle · "!" · title · deadline; a task just completed here keeps its
/// row, with a filled circle and quiet text, until the widget is refreshed.
struct TaskWidgetRow: View {
    let row: WidgetTaskRow
    let isDone: Bool
    let isSmall: Bool
    let strings: WidgetStrings

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Button(intent: CompleteTaskIntent(taskID: row.id)) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isDone ? Palette.statusDone : Palette.textTertiary)
                    .frame(width: Layout.Widget.circleHitWidth, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isDone)
            .accessibilityLabel(Text(verbatim: isDone ? strings.completed : strings.complete))
            if isSmall {
                label
            } else {
                // The row opens its task (V5); in the small widget the whole widget opens the list (V14).
                Link(destination: WidgetEnvironment.url(.task(row.id))) { label }
            }
        }
        .font(Typography.body)
    }

    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: Layout.Widget.rowItemSpacing) {
            title
                .lineLimit(1)
            Spacer(minLength: 0)
            if !isSmall, let deadline = row.deadline {
                Text(verbatim: deadline)
                    .foregroundStyle(isDone ? Palette.textSecondary : color)
                    .fixedSize()
            }
        }
        .contentShape(Rectangle())
    }

    private var title: Text {
        let plain = Text(verbatim: row.title)
            .foregroundStyle(isDone ? Palette.textSecondary : Palette.textPrimary)
        guard row.isHighPriority, !isDone else { return plain }
        let mark = Text(Image(systemName: "exclamationmark"))
            .foregroundStyle(Palette.textSecondary)
            .accessibilityLabel(Text(verbatim: strings.highPriority))
        return Text("\(mark) \(plain)")
    }

    private var color: Color {
        switch row.status {
        case .overdue: Palette.statusOverdue
        case .today: Palette.statusToday
        case .later, nil: Palette.textSecondary
        }
    }
}
