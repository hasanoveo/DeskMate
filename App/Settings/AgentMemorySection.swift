import Agent
import Core
import DesignSystem
import Storage
import SwiftUI

/// Settings → Agent → Memory (plan 011, Q4): whether the agent keeps a memory, and everything in it —
/// to read, edit, delete or add to. Deleting one entry goes back with ⌘Z; deleting all asks first.
struct AgentMemorySection: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.agentMemoryStore) private var store
    @Environment(\.undoManager) private var undoManager
    @Environment(\.locale) private var locale
    /// The entry being edited, or `newEntry` for one being added.
    @State private var editing: UUID?
    @State private var draft = ""
    @State private var problem: String?
    @State private var asksToDeleteAll = false
    @State private var selection: Set<UUID> = []
    @FocusState private var fieldIsFocused: Bool

    /// Stands for the entry being added.
    private static let newEntry = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle(isOn: $settings.agentMemoryEnabled) {
                Text("Memory")
                Text("The agent remembers useful things about you and sends them to the server with every question.")
            }
            if let store {
                entries(store)
                actions(store)
            }
        } footer: {
            Text("Kept only on this Mac. The agent does not save passwords or keys.")
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
        }
        .confirmationDialog(Text("Delete everything the agent remembers?"), isPresented: $asksToDeleteAll) {
            Button("Delete All", role: .destructive) { try? store?.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    // MARK: Entries

    @ViewBuilder
    private func entries(_ store: AgentMemoryStore) -> some View {
        if store.memories.isEmpty, editing != Self.newEntry {
            Text("Nothing remembered yet. Ask the agent to remember something, or add it here.")
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            // The system's list: selection, ↑/↓, Return and double-click to edit, ⌫ to delete.
            List(selection: $selection) {
                ForEach(store.memories) { memory in
                    Group {
                        if editing == memory.id { field } else { row(memory) }
                    }
                    .tag(memory.id)
                }
                if editing == Self.newEntry { field }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: listHeight(store))
            .contextMenu(forSelectionType: UUID.self) { ids in
                if let id = ids.first, ids.count == 1, let memory = store.memories.first(where: { $0.id == id }) {
                    Button("Edit") { beginEditing(memory) }
                }
                Button("Delete") { delete(ids, store: store) }
            } primaryAction: { ids in
                if let id = ids.first, let memory = store.memories.first(where: { $0.id == id }) { beginEditing(memory) }
            }
            .onDeleteCommand { delete(selection, store: store) }
            .onKeyPress(.delete) {
                guard editing == nil, !selection.isEmpty else { return .ignored }
                delete(selection, store: store)
                return .handled
            }
        }
        if let problem {
            Text(verbatim: problem)
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    /// Every entry, up to the most that fit before the list scrolls.
    private func listHeight(_ store: AgentMemoryStore) -> CGFloat {
        let rows = store.memories.count + (editing == Self.newEntry ? 1 : 0)
        return min(CGFloat(max(rows, 1)) * Layout.Settings.memoryRowHeight, Layout.Settings.memoryListMaxHeight)
    }

    private func row(_ memory: AgentMemory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: memory.text)
                .font(Typography.body)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(verbatim: details(memory))
                .font(Typography.small)
                .foregroundStyle(Palette.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(Text(verbatim: memory.text))
        .accessibilityElement(children: .combine)
    }

    private var field: some View {
        TextField(text: $draft, prompt: Text("Something the agent should remember"), axis: .vertical) {
            Text("Memory")
        }
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .lineLimit(1...4)
        .focused($fieldIsFocused)
        .onSubmit(commit)
        .onKeyPress(.escape) { cancelEditing(); return .handled }
        .onChange(of: fieldIsFocused) { _, focused in
            // Leaving the field keeps what was typed, as everywhere in the app.
            if !focused, editing != nil { commit() }
        }
    }

    private func actions(_ store: AgentMemoryStore) -> some View {
        HStack(spacing: Spacing.m) {
            Button {
                beginAdding()
            } label: {
                Label("Add", systemImage: "plus")
            }
            .disabled(store.memories.count >= AgentMemoryLimits.count || editing != nil)
            Spacer()
            if !store.memories.isEmpty {
                Text(verbatim: string("\(store.memories.count) of \(AgentMemoryLimits.count)"))
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
            }
            Button("Delete All…") { asksToDeleteAll = true }
                .disabled(store.memories.isEmpty)
        }
    }

    // MARK: Actions

    private func beginEditing(_ memory: AgentMemory) {
        problem = nil
        draft = memory.text
        editing = memory.id
        fieldIsFocused = true
    }

    private func beginAdding() {
        problem = nil
        draft = ""
        editing = Self.newEntry
        fieldIsFocused = true
    }

    private func cancelEditing() {
        let id = editing
        editing = nil
        draft = ""
        if let id, id != Self.newEntry { selection = [id] }
    }

    private func commit() {
        guard let id = editing, let store else { return }
        let text = draft
        editing = nil
        draft = ""
        do {
            if id == Self.newEntry {
                guard AgentMemoryLimits.cleaned(text) != nil else { return }
                let memory = try store.add(text, source: .user, undoManager: undoManager)
                selection = [memory.id]
            } else if AgentMemoryLimits.cleaned(text) == nil {
                // An emptied entry is deleted, as an emptied line would be.
                try store.delete(id, undoManager: undoManager)
            } else {
                try store.edit(id, text: text, undoManager: undoManager)
                selection = [id]
            }
            undoManager?.setActionName(string("Memory"))
        } catch AgentMemoryError.tooLong {
            problem = string("Too long: at most \(AgentMemoryLimits.length) characters.")
            draft = text
            editing = id
            fieldIsFocused = true
        } catch {
            problem = string("The memory could not be changed.")
        }
    }

    /// Deletes the entries; ⌘Z brings them back. The selection moves to the next entry.
    private func delete(_ ids: Set<UUID>, store: AgentMemoryStore) {
        guard !ids.isEmpty else { return }
        let first = store.memories.firstIndex { ids.contains($0.id) }
        undoManager?.beginUndoGrouping()
        for id in ids { _ = try? store.delete(id, undoManager: undoManager) }
        undoManager?.endUndoGrouping()
        undoManager?.setActionName(string("Memory"))
        if let first, !store.memories.isEmpty {
            selection = [store.memories[min(first, store.memories.count - 1)].id]
        } else {
            selection = []
        }
    }

    // MARK: Texts

    /// "By you · 30 Nov" / "By the agent · 30 Nov".
    private func details(_ memory: AgentMemory) -> String {
        let date = memory.updatedAt.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        let who = memory.source == .user ? string("Added by you") : string("Saved by the agent")
        return "\(who) · \(date)"
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
