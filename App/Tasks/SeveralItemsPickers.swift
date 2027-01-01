import Core
import DesignSystem
import SwiftUI

/// The pickers for several items selected together in a task view (plan 031): deadline,
/// project, tags and people. Attached to every row, shown only at the topmost selected one —
/// there is no detail to anchor them while several are selected (as for several notes, plan 024).
/// Tags and people are only added (A4): a row they all have is checked, a click on it does nothing.
struct SeveralItemsPickers: ViewModifier {
    let store: TaskStore
    let refs: Set<ItemRef>
    @Binding var picker: SeveralItemsPicker?
    let isAnchor: Bool

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        if isAnchor {
            content
                .popover(isPresented: isOpen(.deadline), arrowEdge: .trailing) { localized(deadlinePicker) }
                .popover(isPresented: isOpen(.project), arrowEdge: .trailing) { localized(projectPicker) }
                .popover(isPresented: isOpen(.tags), arrowEdge: .trailing) { localized(tagPicker) }
                .popover(isPresented: isOpen(.people), arrowEdge: .trailing) { localized(peoplePicker) }
        } else {
            content
        }
    }

    private var taskIDs: [UUID] { refs.compactMap(\.taskID).filter { store.task(id: $0) != nil } }
    private var noteIDs: [UUID] { refs.compactMap(\.noteID).filter { store.note(id: $0) != nil } }

    private func isOpen(_ kind: SeveralItemsPicker) -> Binding<Bool> {
        Binding { picker == kind } set: { if !$0 { picker = nil } }
    }

    /// A popover of a list row does not inherit the app's language.
    private func localized(_ view: some View) -> some View {
        view.environment(\.locale, locale)
    }

    private var deadlinePicker: some View {
        let deadlines = Set(taskIDs.map { store.task(id: $0)?.deadline })
        let shared = deadlines.count == 1 ? deadlines.first ?? nil : nil
        return DeadlineEditor(
            deadline: shared,
            formatting: LocalizedFormatting(locale: .formatting(language: locale), timeZone: store.rules.calendar.timeZone)
        ) { deadline in
            try? store.editor.setDeadline(deadline, taskIDs: taskIDs, undoManager: undoManager)
        } onClose: {
            picker = nil
        }
    }

    private var projectPicker: some View {
        let projects = Set(taskIDs.map { store.task(id: $0)?.projectID } + noteIDs.map { store.note(id: $0)?.projectID })
        let shared = projects.count == 1 ? projects.first ?? nil : nil
        return PickerPopover(
            mode: .single,
            prompt: Text("Find or create a project"),
            options: store.library.sortedProjects(locale: locale).map { .init(id: $0.id, name: $0.name) },
            chosen: Set([shared].compactMap { $0 }),
            cleanName: ItemName.cleaned
        ) { projectID in
            try? store.editor.setProject(projectID, taskIDs: taskIDs, noteIDs: noteIDs, undoManager: undoManager)
        } onCreate: { name in
            try? store.editor.setProject(named: name, taskIDs: taskIDs, noteIDs: noteIDs, undoManager: undoManager)
        } onClose: {
            picker = nil
        }
    }

    private var tagPicker: some View {
        let library = store.library
        let sets = taskIDs.map { library.tagIDsByTask[$0] ?? [] } + noteIDs.map { library.tagIDsByNote[$0] ?? [] }
        let shared = sets.dropFirst().reduce(sets.first ?? []) { $0.intersection($1) }
        return PickerPopover(
            mode: .multiple,
            prompt: Text("Find or create a tag"),
            options: library.sortedTags(locale: locale).map { .init(id: $0.id, name: $0.name) },
            chosen: shared,
            cleanName: ItemName.cleanedTag
        ) { tagID in
            guard let tagID, !shared.contains(tagID) else { return }
            try? store.editor.addTag(id: tagID, toTasks: taskIDs, notes: noteIDs, undoManager: undoManager)
        } onCreate: { name in
            _ = try? store.editor.addTag(named: name, toTasks: taskIDs, notes: noteIDs, undoManager: undoManager)
        } onClose: {
            picker = nil
        }
    }

    private var peoplePicker: some View {
        let sets = taskIDs.map { store.library.personIDsByTask[$0] ?? [] }
        let shared = sets.dropFirst().reduce(sets.first ?? []) { $0.intersection($1) }
        return PeoplePicker(
            library: store.library,
            chosen: shared,
            onAdd: { try? store.editor.addPerson(id: $0, toTasks: taskIDs, undoManager: undoManager) },
            onRemove: { _ in },
            onCreate: { _ = try? store.editor.addPerson(named: $0, toTasks: taskIDs, undoManager: undoManager) },
            onClose: { picker = nil }
        )
    }
}
