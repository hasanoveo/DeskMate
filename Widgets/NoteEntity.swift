import AppIntents
import Core
import Foundation

/// A note the Note widget can show (V7). Offered in the system's "Edit Widget" window, whose
/// words are in the Mac's language (V9). A locked note is offered by its title only, as the app's
/// list shows it (V8).
struct NoteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Note"
    static let defaultQuery = NoteQuery()

    let id: UUID
    let title: String
    let isLocked: Bool

    var displayRepresentation: DisplayRepresentation {
        let image = DisplayRepresentation.Image(systemName: isLocked ? "lock.fill" : "note.text")
        return title.isEmpty
            ? DisplayRepresentation(title: "New Note", image: image)
            : DisplayRepresentation(title: "\(title)", image: image)
    }

    init(_ note: WidgetSnapshot.NoteEntry) {
        id = note.id
        title = note.title
        isLocked = note.isLocked
    }

    /// Every note the snapshot knows, most recently changed first.
    static func all(in snapshot: WidgetSnapshot?) -> [NoteEntity] {
        snapshot?.notes.map(NoteEntity.init) ?? []
    }
}

struct NoteQuery: EntityQuery {
    /// The chosen notes that still exist; a deleted one is left out, and the widget then shows the
    /// most recently changed note (V17).
    func entities(for identifiers: [NoteEntity.ID]) async throws -> [NoteEntity] {
        let notes = NoteEntity.all(in: WidgetEnvironment.snapshot())
        return identifiers.compactMap { id in notes.first { $0.id == id } }
    }

    func suggestedEntities() async throws -> [NoteEntity] {
        NoteEntity.all(in: WidgetEnvironment.snapshot())
    }
}
