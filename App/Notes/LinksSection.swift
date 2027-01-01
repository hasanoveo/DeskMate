import Core
import DesignSystem
import SwiftUI

/// The "Links" section of a task's or a note's detail (DESIGN.md §5): what the item is
/// linked to, one line each — notes first, then tasks (plan 023). The section is not shown
/// when there are no links.
struct LinksSection: View {
    struct Item: Identifiable {
        enum Kind {
            /// A note; a locked one shows a small lock after its title.
            case note(isLocked: Bool)
            /// A task; its circle only shows whether it is done.
            case task(isCompleted: Bool)
        }

        /// The task or note the row goes to.
        let ref: ItemRef
        let title: Text
        let kind: Kind

        var id: ItemRef { ref }
    }

    let items: [Item]
    /// Goes to an item (a click, or Return or Space on the focused row).
    let onOpen: (ItemRef) -> Void
    /// Removes the link to an item (the row's context menu).
    let onRemove: (ItemRef) -> Void

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Links")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                // A long list scrolls instead of pushing the text and the properties away.
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        ForEach(items) { item in
                            row(item)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: Layout.Detail.linksMaxHeight)
                .fixedSize(horizontal: false, vertical: true)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func row(_ item: Item) -> some View {
        Button {
            onOpen(item.ref)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                icon(for: item.kind)
                    .accessibilityHidden(true)
                item.title
                    .foregroundStyle(isDimmed(item.kind) ? Palette.textSecondary : Palette.textPrimary)
                    .lineLimit(1)
                if case .note(isLocked: true) = item.kind {
                    Image(systemName: "lock.fill")
                        .font(Typography.small)
                        .foregroundStyle(Palette.textTertiary)
                        .accessibilityLabel(Text("Locked"))
                }
            }
            .font(Typography.body)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove Link") { onRemove(item.ref) }
        }
    }

    @ViewBuilder
    private func icon(for kind: Item.Kind) -> some View {
        switch kind {
        case .note:
            Image(systemName: "note.text")
                .foregroundStyle(Palette.textSecondary)
        case let .task(isCompleted):
            Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isCompleted ? Palette.statusDone : Palette.textTertiary)
        }
    }

    private func isDimmed(_ kind: Item.Kind) -> Bool {
        if case .task(isCompleted: true) = kind { true } else { false }
    }
}

extension Note {
    /// The note's name in lists and pickers: its title, or "New Note" while it has no text.
    func displayTitle(in locale: Locale) -> String {
        let title = title
        guard title.isEmpty else { return title }
        var resource: LocalizedStringResource = "New Note"
        resource.locale = locale
        return String(localized: resource)
    }
}
