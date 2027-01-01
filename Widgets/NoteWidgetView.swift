import Core
import DesignSystem
import SwiftUI
import WidgetKit

/// What the Note widget draws (plan 032, "Not"): the title, the text after it as far as it fits,
/// and when the note last changed. A click anywhere opens the note.
struct NoteWidgetView: View {
    let entry: NoteEntry

    var body: some View {
        NoteWidgetContent(entry: entry)
            .widgetURL(url)
    }

    /// The note; without one, the widget only opens the app.
    private var url: URL? {
        if case let .note(note) = entry.content { WidgetEnvironment.url(.note(note.id)) } else { nil }
    }
}

/// The widget's content; apart from `NoteWidgetView` so it can be drawn outside WidgetKit for
/// checking.
struct NoteWidgetContent: View {
    let entry: NoteEntry

    var body: some View {
        switch entry.content {
        case .missing:
            centered(entry.strings.openApp)
        case .none:
            centered(entry.strings.noNotes)
        case let .note(note):
            VStack(alignment: .leading, spacing: Layout.Widget.noteSpacing) {
                title(note)
                // A locked note shows nothing in place of its text (V8): the snapshot has none.
                if !note.isLocked, !note.body.isEmpty {
                    Text(verbatim: note.body)
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
                Text(verbatim: note.moment)
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func title(_ note: WidgetNoteContent) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Layout.Widget.rowItemSpacing) {
            Group {
                if note.title.isEmpty {
                    Text(verbatim: entry.strings.untitledNote)
                        .foregroundStyle(Palette.textSecondary)
                } else {
                    Text(verbatim: note.title)
                }
            }
            .font(Typography.body.weight(.semibold))
            .lineLimit(1)
            Spacer(minLength: 0)
            if note.isLocked {
                Image(systemName: "lock.fill")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
                    .accessibilityLabel(Text(verbatim: entry.strings.locked))
            }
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
