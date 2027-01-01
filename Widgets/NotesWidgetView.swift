import Core
import DesignSystem
import SwiftUI
import WidgetKit

/// What the Notes widget draws (plan 033; DESIGN.md §13 "Screen layout"): the list's name, then rows of
/// title · lock · time. Small shows only titles.
struct NotesWidgetView: View {
    let entry: NotesEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        NotesWidgetContent(entry: entry, family: family)
            // A click beside the rows opens the list; the small widget has only this link (N7).
            .widgetURL(WidgetEnvironment.url(.notes(entry.source)))
    }
}

/// The widget's content for one size; apart from `NotesWidgetView` so it can be drawn outside
/// WidgetKit, at each size, for checking.
struct NotesWidgetContent: View {
    let entry: NotesEntry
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
                    centered(entry.strings.notesEmpty(list.source))
                } else {
                    VStack(alignment: .leading, spacing: Layout.Widget.rowSpacing) {
                        ForEach(list.rows) { row in
                            if isSmall {
                                NoteWidgetRow(row: row, isSmall: true, strings: entry.strings)
                            } else {
                                // The row opens its note (N7); in the small widget the whole widget opens the list.
                                Link(destination: WidgetEnvironment.url(.note(row.id))) {
                                    NoteWidgetRow(row: row, isSmall: false, strings: entry.strings)
                                }
                            }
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

    private func header(_ list: WidgetNoteList) -> some View {
        HStack(spacing: Layout.Widget.rowItemSpacing) {
            listName(list)
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if isSmall {
                if list.totalCount > 0 {
                    Text(verbatim: entry.formatting.number(list.totalCount))
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                }
            } else {
                Link(destination: WidgetEnvironment.url(.newNote(list.source))) {
                    Image(systemName: "plus")
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                        .accessibilityLabel(Text(verbatim: entry.strings.newNote))
                }
                .help(Text(verbatim: entry.strings.newNote))
            }
        }
    }

    @ViewBuilder private func listName(_ list: WidgetNoteList) -> some View {
        switch list.source {
        case .all:
            Text(verbatim: entry.strings.notesListName(list.source) ?? "")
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

/// One note row (N3, N6): title · lock · time. A note without text reads "New Note"; a locked
/// note shows its title and a lock, never its text.
struct NoteWidgetRow: View {
    let row: WidgetNoteRow
    let isSmall: Bool
    let strings: WidgetStrings

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Layout.Widget.rowItemSpacing) {
            Group {
                if row.title.isEmpty {
                    Text(verbatim: strings.untitledNote)
                        .foregroundStyle(Palette.textSecondary)
                } else {
                    Text(verbatim: row.title)
                        .foregroundStyle(Palette.textPrimary)
                }
            }
            .lineLimit(1)
            if row.isLocked {
                Image(systemName: "lock.fill")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
                    .accessibilityLabel(Text(verbatim: strings.locked))
            }
            Spacer(minLength: 0)
            if !isSmall {
                Text(verbatim: row.moment)
                    .font(Typography.secondary)
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize()
            }
        }
        .font(Typography.body)
        .contentShape(Rectangle())
    }
}
