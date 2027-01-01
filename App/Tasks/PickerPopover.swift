import Core
import DesignSystem
import SwiftUI

/// The project and tag picker (T8): a search field over a short list. Typing filters the
/// list (folded, so "rubluk" finds "Rüblük"); ↑/↓ move the highlight, Return applies it,
/// Escape closes. A name nobody has yet can be created from the last row.
///
/// - Single choice (project): Return applies and closes.
/// - Multiple choice (tags, links): Return checks or unchecks, clears the field and stays
///   open, so several can be added in a row.
///
/// Without `onCreate` the picker only chooses among what exists.
///
/// Options may come in groups (a note's links: notes, then tasks — plan 023): each group gets
/// a small title, an empty group shows none, and ↑/↓ pass over the titles.
struct PickerPopover: View {
    struct Option: Identifiable, Hashable {
        let id: UUID
        let name: String
        /// The index of the option's group in `groupTitles`; `nil` when the list has no groups.
        var group: Int?
    }

    enum Mode {
        /// One choice; "No Project" is offered while something is chosen.
        case single
        case multiple
    }

    let mode: Mode
    let prompt: Text
    /// Options in display order.
    let options: [Option]
    let chosen: Set<UUID>
    /// Cleans a typed name the way it will be stored; `nil` when nothing is left.
    let cleanName: (String) -> String?
    /// An option was picked: its id, or `nil` for "none".
    let onPick: (UUID?) -> Void
    /// A new name was entered; `nil` when nothing can be created here.
    let onCreate: ((String) -> Void)?
    let onClose: () -> Void
    /// The line shown when there is nothing to pick.
    var emptyText = Text("Type a name")
    /// The titles of the groups, in order; options name their group by its index here.
    var groupTitles: [Text] = []
    /// The group a created item joins: only names in it stand in the way of "Create". `nil`
    /// compares with every option.
    var createsInGroup: Int?
    /// The options in the order to show them while something is typed; `nil` — the order of
    /// `options`. People come recently used first, but alphabetically once a name is typed (plan 029, P3).
    var typedOptions: [Option]?

    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var isFocused: Bool

    private enum Row: Hashable {
        case none
        case option(Option)
        case create(String)
    }

    private var rows: [Row] {
        let folded = TextFolding.fold(query.trimmingCharacters(in: .whitespaces))
        var rows: [Row] = []
        if folded.isEmpty, !chosen.isEmpty, mode == .single { rows.append(.none) }
        rows += (folded.isEmpty ? options : typedOptions ?? options)
            .filter { folded.isEmpty || TextFolding.fold($0.name).contains(folded) }
            .map(Row.option)
        if onCreate != nil, let name = cleanName(query),
           !options.contains(where: {
               (createsInGroup == nil || $0.group == createsInGroup) && ItemName.key($0.name) == ItemName.key(name)
           }) {
            rows.append(.create(name))
        }
        return rows
    }

    /// The title to show above a row: its group's, when the row is the first of that group.
    private func groupTitle(above index: Int, in rows: [Row]) -> Text? {
        guard case let .option(option) = rows[index], let group = option.group, groupTitles.indices.contains(group) else {
            return nil
        }
        if index > 0, case let .option(previous) = rows[index - 1], previous.group == group { return nil }
        return groupTitles[group]
    }

    var body: some View {
        let rows = rows
        VStack(alignment: .leading, spacing: Spacing.s) {
            TextField(text: $query, prompt: prompt) { prompt }
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit { apply(rows) }
                .onKeyPress(.downArrow) { move(1, in: rows) }
                .onKeyPress(.upArrow) { move(-1, in: rows) }
                .onChange(of: query) { highlighted = 0 }

            if rows.isEmpty {
                emptyText
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                                if let title = groupTitle(above: index, in: rows) {
                                    title
                                        .font(Typography.small)
                                        .foregroundStyle(Palette.textSecondary)
                                        .padding(.horizontal, Spacing.s)
                                        .padding(.top, index == 0 ? 0 : Spacing.s)
                                        .padding(.bottom, Spacing.xs)
                                        .accessibilityAddTraits(.isHeader)
                                }
                                rowView(row, isHighlighted: index == highlighted)
                                    .id(index)
                                    .onTapGesture { perform(row) }
                            }
                        }
                    }
                    .frame(maxHeight: Layout.Picker.maxListHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .onChange(of: highlighted) { _, index in proxy.scrollTo(index) }
                }
            }
        }
        .padding(Spacing.m)
        .frame(width: Layout.Picker.width)
        .onExitCommand(perform: onClose)
        .onAppear {
            // Start on the current choice, so Return without typing changes nothing.
            highlighted = rows.firstIndex { row in
                if case let .option(option) = row { chosen.contains(option.id) } else { false }
            } ?? 0
        }
        .task {
            try? await Task.sleep(for: .milliseconds(50))
            isFocused = true
        }
    }

    private func rowView(_ row: Row, isHighlighted: Bool) -> some View {
        HStack(spacing: Spacing.s) {
            switch row {
            case .none:
                checkmark(false)
                Text(noneTitle)
                    .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textSecondary)
            case let .option(option):
                checkmark(chosen.contains(option.id))
                Text(verbatim: option.name)
            case let .create(name):
                Image(systemName: "plus").frame(width: Spacing.l)
                Text("Create “\(name)”")
            }
            Spacer(minLength: 0)
        }
        .font(Typography.body)
        .lineLimit(1)
        .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.s)
        .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
        .contentShape(Rectangle())
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityAddTraits(.isButton)
    }

    private func checkmark(_ isOn: Bool) -> some View {
        Image(systemName: "checkmark")
            .opacity(isOn ? 1 : 0)
            .frame(width: Spacing.l)
            .accessibilityHidden(!isOn)
    }

    private var noneTitle: LocalizedStringKey {
        "No Project"
    }

    private func move(_ step: Int, in rows: [Row]) -> KeyPress.Result {
        guard !rows.isEmpty else { return .handled }
        highlighted = min(max(highlighted + step, 0), rows.count - 1)
        return .handled
    }

    private func apply(_ rows: [Row]) {
        guard rows.indices.contains(highlighted) else {
            // Nothing to pick: an empty field closes, like the deadline popover.
            if query.trimmingCharacters(in: .whitespaces).isEmpty { onClose() }
            return
        }
        perform(rows[highlighted])
    }

    private func perform(_ row: Row) {
        switch row {
        case .none: onPick(nil)
        case let .option(option): onPick(option.id)
        case let .create(name): onCreate?(name)
        }
        switch mode {
        case .single:
            onClose()
        case .multiple:
            highlighted = 0
            query = ""
            isFocused = true
        }
    }
}
