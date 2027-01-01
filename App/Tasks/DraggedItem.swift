import CoreTransferable
import Core
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A task or note dragged inside DeskMate (plan 012, T13). Declared in `Info.plist`;
    /// other apps do not read it, so a drop outside the app gives them nothing.
    static let deskMateItem = UTType(exportedAs: "app.deskmate.item")
}

/// What a list row hands to a drag: one task or one note.
struct DraggedItem: Codable, Hashable, Transferable {
    enum Kind: String, Codable {
        case task, note
    }

    let kind: Kind
    let id: UUID

    init(_ ref: ItemRef) {
        switch ref {
        case let .task(id): kind = .task; self.id = id
        case let .note(id): kind = .note; self.id = id
        }
    }

    var ref: ItemRef {
        switch kind {
        case .task: .task(id)
        case .note: .note(id)
        }
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .deskMateItem)
    }
}
