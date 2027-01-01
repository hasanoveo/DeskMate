import Core
import DesignSystem
import SwiftUI

/// The sidebar (DESIGN.md §2): the sections, then Projects and Tags (plan 003).
/// Projects and tags are listed alphabetically, without colors or counters. With the
/// sidebar focused, Return renames the selected project or tag and ⌘⌫ deletes it (undo
/// brings it back); plain ⌫ does nothing here, so a stray key cannot remove one (A3).
struct SidebarView: View {
    @Binding var selection: SidebarItem?
    /// Whether the new-project row is open under the projects.
    @Binding var isAddingProject: Bool

    @Environment(\.locale) private var locale
    @Environment(\.taskStore) private var taskStore
    @Environment(\.undoManager) private var undoManager
    @Environment(\.navigator) private var navigator
    /// The project or tag whose name is being edited in its row.
    @State private var renaming: SidebarItem?
    /// The project or tag row something dragged is over (plan 012, T14).
    @State private var dropTarget: SidebarItem?
    /// Whether the Tags section is open; UI state, restored on the next launch.
    @AppStorage(StateKey.tagsExpanded) private var tagsExpanded = true

    var body: some View {
        List(selection: $selection) {
            ForEach(AppSection.allCases) { section in
                SidebarRow(Text(verbatim: section.title(in: locale)), systemImage: section.systemImage)
                    .badge(section == .today ? taskStore?.todayCount ?? 0 : 0)
                    .tag(SidebarItem.section(section))
            }

            if let taskStore {
                Section {
                    ForEach(taskStore.library.sortedProjects(locale: locale)) { project in
                        projectRow(project, store: taskStore)
                            .tag(SidebarItem.project(project.id))
                    }
                    // The field takes the place of the "New Project" row while it is open.
                    if isAddingProject {
                        newProjectRow(store: taskStore)
                    } else {
                        newProjectButton
                    }
                } header: {
                    Text("Projects")
                }

                // Tags exist only while in use (T4), so the section shows only when there are some.
                let tags = taskStore.library.sortedTags(locale: locale)
                if !tags.isEmpty {
                    Section(isExpanded: $tagsExpanded) {
                        ForEach(tags) { tag in
                            tagRow(tag, store: taskStore)
                                .tag(SidebarItem.tag(tag.id))
                        }
                    } header: {
                        Text("Tags")
                    }
                }
            }
        }
        .contextMenu(forSelectionType: SidebarItem.self) { items in
            if items.isEmpty {
                // The sidebar's empty space.
                newProjectMenuItem
            } else if items.count == 1, let item = items.first, isEditable(item) {
                // The graph of links narrowed to this project or tag (plan 028); off when nothing
                // of it is in the graph.
                let filter = graphFilter(for: item)
                Button("Show in Graph") {
                    if let filter { navigator?.showInGraph(only: filter) }
                }
                .disabled(filter == nil)
                Divider()
                Button("Rename") { renaming = item }
                Divider()
                Button(deleteTitle(item)) { delete(item) }
                if case .project = item {
                    Divider()
                    newProjectMenuItem
                }
            }
        } primaryAction: { items in
            // Double-click renames a project; sections just stay selected.
            if items.count == 1, let item = items.first, isEditable(item) { renaming = item }
        }
        .onKeyPress(.return) {
            guard renaming == nil, let selection, isEditable(selection) else { return .ignored }
            renaming = selection
            return .handled
        }
        // Takes over ⌘⌫ in the Task menu while the sidebar has focus, so it never deletes
        // the task selected in the list.
        .focusedValue(\.sidebarDeletion, sidebarDeletion)
    }

    /// The Task menu's delete item while the sidebar has focus: off while a name is typed,
    /// so ⌘⌫ edits the field instead.
    private var sidebarDeletion: SidebarDeletion {
        guard let selection, isEditable(selection), renaming == nil, !isAddingProject else {
            return SidebarDeletion(delete: nil)
        }
        return SidebarDeletion { delete(selection) }
    }

    // MARK: - Rows

    @ViewBuilder
    private func projectRow(_ project: Project, store: TaskStore) -> some View {
        if renaming == .project(project.id) {
            SidebarEditRow(systemImage: "folder") {
                InlineNameField(text: project.name, placeholder: Text("Project Name")) { name in
                    rename(project, to: name, store: store)
                }
            }
        } else {
            SidebarRow(Text(verbatim: project.name), systemImage: "folder")
                .modifier(SidebarDropTarget(item: .project(project.id), target: $dropTarget) { dropped in
                    drop(dropped, on: .project(project.id), store: store)
                })
        }
    }

    @ViewBuilder
    private func tagRow(_ tag: Tag, store: TaskStore) -> some View {
        if renaming == .tag(tag.id) {
            SidebarEditRow(systemImage: "tag") {
                InlineNameField(text: tag.name, placeholder: Text("Tag Name")) { name in
                    rename(tag, to: name, store: store)
                }
            }
        } else {
            SidebarRow(Text(verbatim: tag.name), systemImage: "tag")
                .modifier(SidebarDropTarget(item: .tag(tag.id), target: $dropTarget) { dropped in
                    drop(dropped, on: .tag(tag.id), store: store)
                })
        }
    }

    /// The quiet, always-visible row that opens the new-project field (Q1, T16). It is a
    /// button, not a list item: it cannot be selected and ↑/↓ pass over it.
    private var newProjectButton: some View {
        Button {
            isAddingProject = true
        } label: {
            // Both parts quiet: the sidebar would otherwise tint the icon with the accent color.
            Label {
                Text("New Project")
            } icon: {
                Image(systemName: "plus")
                    .foregroundStyle(Palette.textSecondary)
            }
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .selectionDisabled()
    }

    private var newProjectMenuItem: some View {
        Button("New Project") { isAddingProject = true }
    }

    private func newProjectRow(store: TaskStore) -> some View {
        SidebarEditRow(systemImage: "folder") {
            InlineNameField(placeholder: Text("Project Name")) { name in
                isAddingProject = false
                // An existing name opens that project instead of making a second one (T3).
                if let name, let project = try? store.editor.createProject(name: name, undoManager: undoManager) {
                    // Select once the field's row has left the list, not while the list is updating.
                    Task { @MainActor in selection = .project(project.id) }
                }
                return nil
            }
        }
        .selectionDisabled()
    }

    // MARK: - Actions

    /// Tasks or notes dropped on a project (moves them there) or a tag (adds the tag): one undo
    /// step for all of them dropped together (T14, plan 024, plan 031). Nothing happens to what is
    /// there already.
    private func drop(_ items: [DraggedItem], on target: SidebarItem, store: TaskStore) -> Bool {
        let noteIDs = items.compactMap(\.ref.noteID)
        let taskIDs = items.compactMap(\.ref.taskID)
        guard !items.isEmpty else { return false }
        switch target {
        case let .project(projectID):
            try? store.editor.setProject(projectID, taskIDs: taskIDs, noteIDs: noteIDs, undoManager: undoManager)
        case let .tag(tagID):
            try? store.editor.addTag(id: tagID, toTasks: taskIDs, notes: noteIDs, undoManager: undoManager)
        case .section:
            return false
        }
        return true
    }

    private func isEditable(_ item: SidebarItem) -> Bool {
        switch item {
        case .section: false
        case .project, .tag: true
        }
    }

    /// The graph's filter for one project or tag; `nil` when none of its items has a link.
    private func graphFilter(for item: SidebarItem) -> GraphFilter? {
        guard let taskStore, navigator != nil else { return nil }
        let choices = GraphFilter.choices(in: taskStore.library)
        switch item {
        case let .project(id) where choices.projects.contains(id): return GraphFilter(projects: [id])
        case let .tag(id) where choices.tags.contains(id): return GraphFilter(tags: [id])
        default: return nil
        }
    }

    private func deleteTitle(_ item: SidebarItem) -> LocalizedStringKey {
        if case .tag = item { "Delete Tag" } else { "Delete Project" }
    }

    /// Renames a project; a name another project has keeps the field open with a note.
    private func rename(_ project: Project, to name: String?, store: TaskStore) -> LocalizedStringKey? {
        guard let name else {
            renaming = nil
            return nil
        }
        do {
            try store.editor.renameProject(id: project.id, to: name, undoManager: undoManager)
        } catch is NameTakenError {
            return "This name is already taken"
        } catch {}
        renaming = nil
        return nil
    }

    /// Renames a tag; a name another tag has keeps the field open with a note.
    private func rename(_ tag: Tag, to name: String?, store: TaskStore) -> LocalizedStringKey? {
        guard let name else {
            renaming = nil
            return nil
        }
        do {
            try store.editor.renameTag(id: tag.id, to: name, undoManager: undoManager)
        } catch is NameTakenError {
            return "This name is already taken"
        } catch {}
        renaming = nil
        return nil
    }

    /// Deletes a project (its tasks stay) or a tag (taken off its tasks) and shows All if
    /// it was open. Undo brings it back.
    private func delete(_ item: SidebarItem) {
        guard let taskStore else { return }
        if selection == item { selection = .section(.all) }
        switch item {
        case let .project(id): try? taskStore.editor.deleteProject(id: id, undoManager: undoManager)
        case let .tag(id): try? taskStore.editor.deleteTag(id: id, undoManager: undoManager)
        case .section: break
        }
    }
}

/// A sidebar row whose name is being edited: the icon stays on the first line when a
/// note appears under the field.
struct SidebarEditRow<Field: View>: View {
    let systemImage: String
    @ViewBuilder let field: Field

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: systemImage)
                .symbolRenderingMode(.monochrome)
            field
        }
        // Lines the icon up with the icons of the sidebar's other rows.
        .padding(.leading, Spacing.xs)
    }
}

/// A project or tag row that takes a dragged task or note: the whole row is the target, and
/// it is highlighted while something is over it (plan 012, T14). Sections and the
/// "New Project" row are not targets, so the system shows that a drop is not possible there.
private struct SidebarDropTarget: ViewModifier {
    let item: SidebarItem
    @Binding var target: SidebarItem?
    /// Several notes may come at once (plan 024).
    let onDrop: ([DraggedItem]) -> Bool

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .dropDestination(for: DraggedItem.self) { items, _ in
                onDrop(items)
            } isTargeted: { isOver in
                if isOver {
                    target = item
                } else if target == item {
                    target = nil
                }
            }
            .listRowBackground(
                RoundedRectangle(cornerRadius: Radius.medium)
                    .fill(target == item ? Palette.dropTarget : Color.clear)
                    .padding(.horizontal, Layout.List.rowInset)
            )
    }
}
