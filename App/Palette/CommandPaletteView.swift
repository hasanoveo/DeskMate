import Core
import DesignSystem
import SwiftUI

/// The ⌘K command palette (DESIGN.md §6, plan 004): a search field over grouped results.
/// Typing searches; ↑/↓ move the highlight across all groups, Return runs it, Escape closes.
struct CommandPaletteView: View {
    @Bindable var palette: PaletteModel
    let store: TaskStore?
    /// The commands available now, in order, with their titles (Q4).
    let commands: [(PaletteCommand, String)]
    /// Runs a row: shows a task, goes to a section, project or tag, or runs a command.
    let run: (PaletteItem) -> Void

    @Environment(\.locale) private var locale
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if palette.people != nil, let store {
                // The people popup (plan 029): its own field, list and person.
                PeoplePaletteView(palette: palette, store: store)
            } else {
                // ⌘⌫ belongs to the field while the palette is open: the menus' "Delete" must not
                // reach the task or note selected behind it (found in plan 029).
                Group { searchContent }
                    .focusedSceneValue(\.peopleDeletion, PeopleDeletion(delete: nil))
            }
        }
        .frame(maxWidth: Layout.Palette.width)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.large))
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - Parts

    /// The search field over the results, or over a note's headings.
    @ViewBuilder private var searchContent: some View {
        field
        if let headings = palette.headings {
            // A note's table of contents (plan 019): only its headings.
            let shown = shownHeadings(headings)
            if !shown.isEmpty {
                Divider()
                headingsList(shown, of: headings)
            } else {
                Divider()
                noResults
            }
        } else {
            let results = results
            if !results.items.isEmpty {
                Divider()
                list(results)
            } else if showsNoResults {
                Divider()
                noResults
            }
        }
    }

    private var noResults: some View {
        Text("No results")
            .font(Typography.secondary)
            .foregroundStyle(Palette.textSecondary)
            .padding(Spacing.m)
    }

    private var field: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
            TextField(text: $palette.text, prompt: prompt) {
                prompt
            }
            .textFieldStyle(.plain)
            .font(Typography.body)
            .focused($isFieldFocused)
            // The field exists only once the panel is on screen.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                isFieldFocused = true
            }
            // Rows are read when the key is pressed: closures kept by the field may be older
            // than the last results.
            .onSubmit {
                if let headings = palette.headings {
                    let shown = shownHeadings(headings)
                    guard shown.indices.contains(palette.highlighted) else { return }
                    palette.go(to: shown[palette.highlighted])
                    return
                }
                let items = results.items
                guard items.indices.contains(palette.highlighted) else { return }
                run(items[palette.highlighted])
            }
            .onKeyPress(.downArrow) { move(1, count: rowCount) }
            .onKeyPress(.upArrow) { move(-1, count: rowCount) }
            .onExitCommand { palette.dismiss() }
        }
        .padding(Spacing.m)
    }

    private var prompt: Text {
        palette.headings == nil ? Text("Search or type a command") : Text("Find a heading")
    }

    private var rowCount: Int {
        if let headings = palette.headings { return shownHeadings(headings).count }
        return results.items.count
    }

    // MARK: - Headings (plan 019)

    private func shownHeadings(_ headings: PaletteModel.Headings) -> [MarkdownHeading] {
        MarkdownHeadings.filter(headings.all, by: palette.text)
    }

    /// The headings in the order of the text: a deeper one is indented, at most two steps under
    /// the note's top level. The list is made lazily: a book has thousands of headings.
    private func headingsList(_ shown: [MarkdownHeading], of headings: PaletteModel.Headings) -> some View {
        let topLevel = headings.all.map(\.level).min() ?? 1
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, heading in
                        let isHighlighted = index == palette.highlighted
                        Text(verbatim: heading.title)
                            .font(Typography.body)
                            .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.leading, CGFloat(min(heading.level - topLevel, 2)) * Spacing.l)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, Spacing.xs)
                            .padding(.horizontal, Spacing.s)
                            .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
                            .contentShape(Rectangle())
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
                            .id(index)
                            .onTapGesture { palette.go(to: heading) }
                    }
                }
                .padding(Spacing.s)
            }
            .frame(maxHeight: Layout.Palette.maxListHeight)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: palette.highlighted) { _, index in proxy.scrollTo(index) }
            // The heading being read is in view when the list opens.
            .onAppear { proxy.scrollTo(palette.highlighted, anchor: .center) }
        }
    }

    private func list(_ results: PaletteResults) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Self.numbered(results.groups), id: \.group.kind) { group, start in
                        Text(title(of: group.kind))
                            .font(Typography.small)
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.horizontal, Spacing.s)
                            .padding(.top, Spacing.s)
                            .padding(.bottom, Spacing.xs)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(group.items.enumerated()), id: \.element) { offset, item in
                            row(item, isHighlighted: start + offset == palette.highlighted)
                                .id(start + offset)
                                .onTapGesture { run(item) }
                        }
                    }
                }
                .padding(.horizontal, Spacing.s)
                .padding(.bottom, Spacing.s)
            }
            .frame(maxHeight: Layout.Palette.maxListHeight)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: palette.highlighted) { _, index in proxy.scrollTo(index) }
        }
    }

    @ViewBuilder
    private func row(_ item: PaletteItem, isHighlighted: Bool) -> some View {
        Group {
            switch item {
            case let .task(id):
                if let store, let task = store.task(id: id) {
                    PaletteTaskRow(task: task, store: store, query: SearchQuery(palette.text), isHighlighted: isHighlighted)
                }
            case let .note(id):
                if let store, let note = store.note(id: id) {
                    PaletteNoteRow(note: note, store: store, query: SearchQuery(palette.text), isHighlighted: isHighlighted)
                }
            case let .navigation(destination):
                navigationRow(destination, isHighlighted: isHighlighted)
            case let .person(id):
                personRow(id, isHighlighted: isHighlighted)
            case let .command(command):
                commandRow(command, isHighlighted: isHighlighted)
            case let .askAgent(text):
                agentRow(text, isHighlighted: isHighlighted)
            }
        }
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.s)
        .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    /// A section, project or tag: its sidebar symbol and name.
    private func navigationRow(_ destination: SidebarItem, isHighlighted: Bool) -> some View {
        let (symbol, name): (String, String) = switch destination {
        case let .section(section): (section.systemImage, section.title(in: locale))
        case let .project(id): ("folder", store?.library.project(id: id)?.name ?? "")
        case let .tag(id): ("tag", store?.library.tag(id: id)?.name ?? "")
        }
        return Label {
            Text(verbatim: name).lineLimit(1)
        } icon: {
            Image(systemName: symbol)
        }
        .font(Typography.body)
        .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A person (plan 029, A5): the symbol of people and the name.
    private func personRow(_ id: UUID, isHighlighted: Bool) -> some View {
        Label {
            Text(verbatim: store?.library.person(id: id)?.name ?? "").lineLimit(1)
        } icon: {
            Image(systemName: "person")
        }
        .font(Typography.body)
        .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A command: its title and, at the end, the shortcut of the same menu item.
    private func commandRow(_ command: PaletteCommand, isHighlighted: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(verbatim: commands.first { $0.0 == command }?.1 ?? "")
                .font(Typography.body)
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
                .lineLimit(1)
            Spacer(minLength: Spacing.s)
            Text(verbatim: command.shortcut)
                .font(Typography.small)
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textSecondary)
                .fixedSize()
        }
    }

    /// Asks the agent the typed text (plan 009, T13).
    private func agentRow(_ text: String, isHighlighted: Bool) -> some View {
        Label {
            Text("Ask the Agent: “\(text)”").lineLimit(1)
        } icon: {
            Image(systemName: "sparkles")
        }
        .font(Typography.body)
        .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Logic

    /// Each group with the index of its first row among all rows.
    private static func numbered(_ groups: [PaletteGroup]) -> [(group: PaletteGroup, start: Int)] {
        var start = 0
        return groups.map { group in
            defer { start += group.items.count }
            return (group, start)
        }
    }

    private var results: PaletteResults {
        PaletteResults.make(
            text: palette.text,
            hits: palette.hits,
            library: store?.library ?? .empty,
            sectionTitle: { $0.title(in: locale) },
            commands: commands,
            locale: locale,
            asksAgent: true
        )
    }

    /// "No results" only once the index has answered for the current text.
    private var showsNoResults: Bool {
        !palette.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && palette.hitsText == palette.text
    }

    private func title(of kind: PaletteGroup.Kind) -> LocalizedStringKey {
        switch kind {
        case .tasks: "Tasks"
        case .notes: "Notes"
        case .people: "People"
        case .navigation: "Go To"
        case .commands: "Commands"
        case .agent: "Agent"
        }
    }

    private func move(_ step: Int, count: Int) -> KeyPress.Result {
        guard count > 0 else { return .handled }
        palette.highlighted = min(max(palette.highlighted + step, 0), count - 1)
        return .handled
    }
}

/// A task in the palette: circle · title (and the matching line of its notes or checklist
/// when the title itself does not match) · deadline, or the day it was completed.
struct PaletteTaskRow: View {
    let task: TaskItem
    let store: TaskStore
    let query: SearchQuery?
    let isHighlighted: Bool

    @Environment(\.locale) private var locale

    var body: some View {
        let rules = store.rules
        let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: rules.calendar.timeZone)
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : (task.isCompleted ? Palette.statusDone : Palette.textTertiary))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: task.title)
                    .font(Typography.body)
                    .foregroundStyle(textColor(primary: !task.isCompleted))
                    .lineLimit(1)
                if let snippet {
                    Text(verbatim: snippet)
                        .font(Typography.secondary)
                        .foregroundStyle(textColor(primary: false))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Spacing.s)
            trailing(formatting: formatting, rules: rules)
                .font(Typography.small)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityValue(task.isCompleted ? Text("task.completedState") : Text(verbatim: ""))
    }

    /// The matching line of the notes or checklist, when the title does not match.
    private var snippet: String? {
        guard let query, !query.matches(task.title) else { return nil }
        let body = ([task.notes] + store.library.subtasks(ofTask: task.id).map(\.title)).joined(separator: "\n")
        return SearchSnippet.snippet(in: body, for: query)
    }

    @ViewBuilder
    private func trailing(formatting: LocalizedFormatting, rules: TaskViewRules) -> some View {
        if let completedAt = task.completedAt {
            Text(verbatim: formatting.completedDay(completedAt, now: store.now))
                .foregroundStyle(textColor(primary: false))
        } else if let deadline = task.deadline {
            Text(verbatim: formatting.deadline(deadline, now: store.now))
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : color(for: deadline, rules: rules))
        }
    }

    private func textColor(primary: Bool) -> Color {
        if isHighlighted { return Palette.textOnHighlight }
        return primary ? Palette.textPrimary : Palette.textSecondary
    }

    private func color(for deadline: Deadline, rules: TaskViewRules) -> Color {
        switch rules.status(of: deadline, now: store.now) {
        case .overdue: Palette.statusOverdue
        case .today: Palette.statusToday
        case .later: Palette.textSecondary
        }
    }
}

/// A note in the palette: note mark · title (and the matching line of its text when the
/// title itself does not match) · the day it last changed.
struct PaletteNoteRow: View {
    let note: Note
    let store: TaskStore
    let query: SearchQuery?
    let isHighlighted: Bool

    @Environment(\.locale) private var locale

    var body: some View {
        let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: store.rules.calendar.timeZone)
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: "note.text")
                .foregroundStyle(textColor(primary: false))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: note.displayTitle(in: locale))
                    .font(Typography.body)
                    .foregroundStyle(textColor(primary: true))
                    .lineLimit(1)
                if let snippet {
                    Text(verbatim: snippet)
                        .font(Typography.secondary)
                        .foregroundStyle(textColor(primary: false))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Spacing.s)
            Text(verbatim: formatting.completedDay(note.updatedAt, now: store.now))
                .font(Typography.small)
                .foregroundStyle(textColor(primary: false))
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The matching line of the text, when the title does not match.
    private var snippet: String? {
        // A locked note is found by its title only; its text is not shown (plan 015).
        guard let query, !note.isLocked, !query.matches(note.title) else { return nil }
        return SearchSnippet.snippet(in: NoteText.textAfterTitle(of: note.body), for: query)
    }

    private func textColor(primary: Bool) -> Color {
        if isHighlighted { return Palette.textOnHighlight }
        return primary ? Palette.textPrimary : Palette.textSecondary
    }
}
