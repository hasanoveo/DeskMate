import Core
import DesignSystem
import SwiftUI

/// The people of a task or a note in its properties row (plan 029, A2): `person.2` and the
/// names, alphabetically. Nothing when there are none. A click opens the picker (P9).
struct PeopleProperty: View {
    let people: [Person]
    let open: () -> Void

    var body: some View {
        if !people.isEmpty {
            Button(action: open) {
                Label {
                    Text(verbatim: people.map(\.name).joined(separator: ", "))
                        .truncationMode(.tail)
                } icon: {
                    Image(systemName: "person.2")
                }
            }
            .buttonStyle(.plain)
            .help(Text("Change People"))
        }
    }
}

/// The people picker of a task or a note (P8): the project and tag picker with several choices.
/// Recently used people come first; once a name is typed, the matches come alphabetically and
/// a new name can be added from the last row.
struct PeoplePicker: View {
    let library: TaskLibrary
    /// The people on the task or note now.
    let chosen: Set<UUID>
    let onAdd: (UUID) -> Void
    let onRemove: (UUID) -> Void
    let onCreate: (String) -> Void
    let onClose: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        PickerPopover(
            mode: .multiple,
            prompt: Text("Find or add a person"),
            options: library.peopleForPicking(locale: locale).map { .init(id: $0.id, name: $0.name) },
            chosen: chosen,
            cleanName: ItemName.cleaned,
            onPick: { id in
                guard let id else { return }
                if chosen.contains(id) { onRemove(id) } else { onAdd(id) }
            },
            onCreate: onCreate,
            onClose: onClose,
            typedOptions: library.sortedPeople(locale: locale).map { .init(id: $0.id, name: $0.name) }
        )
    }
}
