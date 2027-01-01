import Core
import DesignSystem
import SwiftUI

/// ⌘⌫ while the people popup is open (plan 029, A4): it deletes the highlighted person, never
/// the task or note selected behind the popup. `delete` is `nil` when there is nothing to delete;
/// the plain ⌘K palette sets it so too, leaving ⌘⌫ to its field.
struct PeopleDeletion {
    let delete: (() -> Void)?
}

extension FocusedValues {
    @Entry var peopleDeletion: PeopleDeletion?
}

/// The people popup (plan 029, P4, P12): a mode of the ⌘K palette with two levels — the list
/// of everyone, and one person with their open tasks and notes.
struct PeoplePaletteView: View {
    @Bindable var palette: PaletteModel
    let store: TaskStore

    var body: some View {
        Group {
            if let id = palette.people?.person, let person = store.library.person(id: id) {
                PersonPage(palette: palette, store: store, person: person)
                    .id(id)
            } else {
                PeopleListPage(palette: palette, store: store)
            }
        }
        // The person shown was deleted (undo of "New Person"): back to the list. A person just
        // created is not in the library for a moment; that is not a deletion.
        .onChange(of: palette.people?.person.map { store.library.person(id: $0) != nil }) { existed, exists in
            if existed == true, exists == false { palette.leavePerson() }
        }
    }
}

// MARK: - The list

/// Everyone, alphabetically; typing narrows by name or mail address, and a new name can be
/// created from the last row (A4).
private struct PeopleListPage: View {
    @Bindable var palette: PaletteModel
    let store: TaskStore

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager
    @Environment(\.navigator) private var navigator
    @FocusState private var isFieldFocused: Bool

    private var rows: [PeopleListRow] {
        PeopleList.rows(text: palette.text, library: store.library, locale: locale)
    }

    var body: some View {
        let rows = rows
        VStack(alignment: .leading, spacing: 0) {
            field(rows)
            if !rows.isEmpty {
                Divider()
                list(rows)
            } else if store.library.people.isEmpty {
                Divider()
                Text("No people yet. Type a name and press Return.")
                    .font(Typography.secondary)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(Spacing.m)
            }
        }
        .onChange(of: rows.count) { _, count in
            palette.highlighted = min(palette.highlighted, max(count - 1, 0))
        }
        .focusedSceneValue(\.peopleDeletion, PeopleDeletion(delete: highlightedPerson(in: rows).map { id in { delete(id) } }))
    }

    private func field(_ rows: [PeopleListRow]) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
            TextField(text: $palette.text, prompt: Text("Find or add a person")) {
                Text("Find or add a person")
            }
            .textFieldStyle(.plain)
            .font(Typography.body)
            .focused($isFieldFocused)
            .task {
                // Once the field is in the window.
                try? await Task.sleep(for: .milliseconds(50))
                isFieldFocused = true
            }
            // Rows are read when the key is pressed: closures kept by the field may be older.
            .onSubmit {
                let rows = self.rows
                guard rows.indices.contains(palette.highlighted) else { return }
                run(rows[palette.highlighted])
            }
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            .onExitCommand { palette.dismiss() }
        }
        .padding(Spacing.m)
    }

    private func list(_ rows: [PeopleListRow]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                        rowView(row, isHighlighted: index == palette.highlighted)
                            .id(index)
                            .onTapGesture { run(row) }
                    }
                }
                .padding(Spacing.s)
            }
            .frame(maxHeight: Layout.Palette.maxListHeight)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: palette.highlighted) { _, index in proxy.scrollTo(index) }
        }
    }

    @ViewBuilder
    private func rowView(_ row: PeopleListRow, isHighlighted: Bool) -> some View {
        Group {
            switch row {
            case let .person(id):
                if let person = store.library.person(id: id) {
                    PersonListRow(person: person, openTasks: store.library.openTaskCount(ofPerson: id), isHighlighted: isHighlighted)
                        .contextMenu {
                            // The graph narrowed to this person (P22); off when nothing of theirs
                            // can be in it.
                            Button("Show in Graph") { navigator?.showInGraph(person: id) }
                                .disabled(!GraphFilter.choices(in: store.library, layers: .people).people.contains(id))
                            Divider()
                            Button("Delete") { delete(id) }
                        }
                }
            case let .create(name):
                Label {
                    Text("Create “\(name)”").lineLimit(1)
                } icon: {
                    Image(systemName: "plus")
                }
                .font(Typography.body)
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.s)
        .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private func highlightedPerson(in rows: [PeopleListRow]) -> UUID? {
        guard rows.indices.contains(palette.highlighted), case let .person(id) = rows[palette.highlighted] else { return nil }
        return id
    }

    /// Opens a person; a new name is created first.
    private func run(_ row: PeopleListRow) {
        switch row {
        case let .person(id):
            palette.openPerson(id)
        case let .create(name):
            guard let created = try? store.editor.createPerson(name: name, undoManager: undoManager) else { return }
            palette.openPerson(created.id)
        }
    }

    /// Deletes a person with their links: one ⌘Z brings everything back (P13).
    private func delete(_ id: UUID) {
        try? store.editor.deletePerson(id: id, undoManager: undoManager)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let count = rows.count
        guard count > 0 else { return .handled }
        palette.highlighted = min(max(palette.highlighted + step, 0), count - 1)
        return .handled
    }
}

/// A person in the list: name, mail address when there is one, and how many open tasks
/// they are on (none: no number).
private struct PersonListRow: View {
    let person: Person
    let openTasks: Int
    let isHighlighted: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(verbatim: person.name)
                .font(Typography.body)
                .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
                .lineLimit(1)
            if person.hasEmail {
                Text(verbatim: person.email)
                    .font(Typography.secondary)
                    .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: Spacing.s)
            if openTasks > 0 {
                Text(verbatim: "\(openTasks)")
                    .font(Typography.small)
                    .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textSecondary)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(openTasks > 0 ? Text("Open tasks: \(openTasks)") : Text(verbatim: ""))
    }
}

// MARK: - One person

/// One person (A5): the name and mail address, edited in place, over their open tasks and
/// their notes. Return or a click opens one; Escape and "‹" go back to the list.
private struct PersonPage: View {
    @Bindable var palette: PaletteModel
    let store: TaskStore
    let person: Person

    private enum Focus: Hashable {
        case name, email, items
    }

    @Environment(\.navigator) private var navigator
    @Environment(\.undoManager) private var undoManager
    @FocusState private var focus: Focus?
    @State private var name: String
    @State private var email: String
    @State private var nameProblem: LocalizedStringKey?
    @State private var emailProblem: LocalizedStringKey?

    init(palette: PaletteModel, store: TaskStore, person: Person) {
        self.palette = palette
        self.store = store
        self.person = person
        _name = State(initialValue: person.name)
        _email = State(initialValue: person.email)
    }

    /// Open tasks in All's order, then notes, most recently changed first.
    private var tasks: [TaskItem] {
        store.rules.tasks(store.library.tasks(ofPerson: person.id), in: .all, now: store.now)
    }

    private var notes: [Note] { store.library.notes(ofPerson: person.id) }

    var body: some View {
        let tasks = tasks
        let notes = notes
        let items = tasks.map { ItemRef.task($0.id) } + notes.map { ItemRef.note($0.id) }
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if items.isEmpty {
                Text("No open tasks or notes for this person")
                    .font(Typography.secondary)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(Spacing.m)
            } else {
                list(tasks: tasks, notes: notes)
            }
        }
        // The keys of the list: the whole page takes them while no field is typed in.
        .focusable()
        .focused($focus, equals: .items)
        .focusEffectDisabled()
        .onKeyPress(.downArrow) { move(1, count: items.count) }
        .onKeyPress(.upArrow) { move(-1, count: items.count) }
        .onKeyPress(.return) {
            guard focus == .items, items.indices.contains(palette.highlighted) else { return .ignored }
            open(items[palette.highlighted])
            return .handled
        }
        .onExitCommand { palette.leavePerson() }
        .task {
            try? await Task.sleep(for: .milliseconds(50))
            focus = .items
        }
        .onChange(of: focus) { old, _ in
            // Leaving a field keeps a valid edit and drops one with a problem.
            if old == .name { finishName() }
            if old == .email { finishEmail() }
        }
        // Changed elsewhere (undo): the fields follow unless they are being typed in.
        .onChange(of: person) {
            if focus != .name { name = person.name }
            if focus != .email { email = person.email }
        }
        .onChange(of: items.count) { _, count in
            palette.highlighted = min(palette.highlighted, max(count - 1, 0))
        }
        .focusedSceneValue(\.peopleDeletion, PeopleDeletion(delete: nil))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Button {
                palette.leavePerson()
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.textSecondary)
            .help(Text("Back"))
            VStack(alignment: .leading, spacing: Spacing.xs) {
                TextField(text: $name, prompt: Text("Type a name")) { Text("Name") }
                    .textFieldStyle(.plain)
                    .font(Typography.title)
                    .accessibilityLabel(Text("Name"))
                    .focused($focus, equals: .name)
                    .onSubmit { if saveName() { focus = .items } }
                    .onExitCommand {
                        name = person.name
                        focus = .items
                    }
                    .onChange(of: name) { nameProblem = nil }
                problemLine(nameProblem)
                TextField(text: $email, prompt: Text("Add Mail")) { Text("Mail Address") }
                    .textFieldStyle(.plain)
                    .font(Typography.secondary)
                    .foregroundStyle(Palette.textSecondary)
                    .focused($focus, equals: .email)
                    .accessibilityLabel(Text("Mail Address"))
                    .onSubmit { if saveEmail() { focus = .items } }
                    .onExitCommand {
                        email = person.email
                        focus = .items
                    }
                    .onChange(of: email) { emailProblem = nil }
                problemLine(emailProblem)
            }
        }
        .padding(Spacing.m)
    }

    @ViewBuilder
    private func problemLine(_ problem: LocalizedStringKey?) -> some View {
        if let problem {
            Text(problem)
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func list(tasks: [TaskItem], notes: [Note]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !tasks.isEmpty {
                        sectionTitle("Tasks")
                        ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                            itemRow(isHighlighted: index == palette.highlighted) {
                                PaletteTaskRow(task: task, store: store, query: nil, isHighlighted: index == palette.highlighted)
                            }
                            .id(index)
                            .onTapGesture { open(.task(task.id)) }
                        }
                    }
                    if !notes.isEmpty {
                        sectionTitle("Notes")
                        ForEach(Array(notes.enumerated()), id: \.element.id) { offset, note in
                            let index = tasks.count + offset
                            itemRow(isHighlighted: index == palette.highlighted) {
                                PaletteNoteRow(note: note, store: store, query: nil, isHighlighted: index == palette.highlighted)
                            }
                            .id(index)
                            .onTapGesture { open(.note(note.id)) }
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

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(Typography.small)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, Spacing.s)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    private func itemRow(isHighlighted: Bool, @ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(.vertical, Spacing.xs)
            .padding(.horizontal, Spacing.s)
            .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    /// Opens a task or note: the popup closes; Back (⌘[) returns to what was shown.
    private func open(_ ref: ItemRef) {
        palette.dismiss()
        navigator?.open(ref)
    }

    /// Saves the typed name; `false` when another person has it (the field stays open with a note).
    private func saveName() -> Bool {
        guard let cleaned = ItemName.cleaned(name) else {
            name = person.name
            return true
        }
        guard cleaned != person.name else {
            name = cleaned
            return true
        }
        do {
            try store.editor.renamePerson(id: person.id, to: cleaned, undoManager: undoManager)
            name = cleaned
            return true
        } catch is NameTakenError {
            nameProblem = "This name is already taken"
            return false
        } catch {
            name = person.name
            return true
        }
    }

    /// Saves the typed address; `false` when it is not one. Empty text removes the address.
    private func saveEmail() -> Bool {
        guard email.trimmingCharacters(in: .whitespacesAndNewlines) != person.email else {
            email = person.email
            return true
        }
        do {
            try store.editor.setEmail(email, ofPerson: person.id, undoManager: undoManager)
            email = PersonEmail.cleaned(email) ?? person.email
            return true
        } catch is InvalidEmailError {
            emailProblem = "This is not a mail address"
            return false
        } catch {
            email = person.email
            return true
        }
    }

    private func finishName() {
        if !saveName() {
            name = person.name
            nameProblem = nil
        }
    }

    private func finishEmail() {
        if !saveEmail() {
            email = person.email
            emailProblem = nil
        }
    }

    private func move(_ step: Int, count: Int) -> KeyPress.Result {
        guard focus == .items else { return .ignored }
        guard count > 0 else { return .handled }
        palette.highlighted = min(max(palette.highlighted + step, 0), count - 1)
        return .handled
    }
}
