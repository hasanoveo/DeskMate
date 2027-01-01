import Core
import Foundation

/// People (plan 029): the list itself, and adding them to tasks and notes. Every action is one
/// undo step, like the rest of the editor.
extension TaskEditor {
    // MARK: - The list

    /// Creates a person. When someone with the same name key exists (P10), returns them unchanged
    /// instead; `nil` for an empty name. An address that is not one throws `InvalidEmailError`.
    @discardableResult
    public func createPerson(name: String, email: String = "", undoManager: UndoManager?) throws -> Person? {
        guard let cleanedEmail = PersonEmail.cleaned(email) else { throw InvalidEmailError() }
        guard let (person, created) = try findOrMakePerson(name) else { return nil }
        guard created else { return person }
        var new = person
        new.email = cleanedEmail
        try apply([.insertPerson(new)], action: .createPerson, undoManager: undoManager)
        return new
    }

    /// Renames a person. An empty name changes nothing; a name someone else has throws
    /// `NameTakenError` and changes nothing.
    public func renamePerson(id: UUID, to name: String, undoManager: UndoManager?) throws {
        guard let cleaned = ItemName.cleaned(name), let old = try repository.person(id: id) else { return }
        if let other = try repository.person(nameKey: ItemName.key(cleaned)), other.id != id {
            throw NameTakenError(name: other.name)
        }
        var new = old
        new.name = cleaned
        guard new != old else { return }
        new.updatedAt = timestamp()
        try apply([.updatePerson(old: old, new: new)], action: .editPerson, undoManager: undoManager)
    }

    /// Sets a person's mail address; empty text removes it. An address that is not one throws
    /// `InvalidEmailError` and changes nothing.
    public func setEmail(_ email: String, ofPerson id: UUID, undoManager: UndoManager?) throws {
        guard let cleaned = PersonEmail.cleaned(email) else { throw InvalidEmailError() }
        guard let old = try repository.person(id: id), old.email != cleaned else { return }
        var new = old
        new.email = cleaned
        new.updatedAt = timestamp()
        try apply([.updatePerson(old: old, new: new)], action: .editPerson, undoManager: undoManager)
    }

    /// Deletes a person and takes them off every task and note (P13); undo brings all of it back.
    public func deletePerson(id: UUID, undoManager: UndoManager?) throws {
        guard let person = try repository.person(id: id) else { return }
        let unlinks = try repository.taskLinks(ofPerson: id).map {
            DataChange.unlinkTaskPerson(taskID: $0.taskID, personID: id, at: $0.at)
        } + repository.noteLinks(ofPerson: id).map {
            DataChange.unlinkNotePerson(noteID: $0.noteID, personID: id, at: $0.at)
        }
        try apply(unlinks + [.deletePerson(person)], action: .deletePerson, undoManager: undoManager)
    }

    // MARK: - Tasks

    /// Adds an existing person to a task; nothing happens when they are on it already.
    public func addPerson(id personID: UUID, toTask taskID: UUID, undoManager: UndoManager?) throws {
        guard try repository.task(id: taskID) != nil, try repository.person(id: personID) != nil,
              try !repository.personLinks(ofTask: taskID).contains(where: { $0.personID == personID }) else { return }
        try apply([.linkTaskPerson(taskID: taskID, personID: personID, at: timestamp())], action: .changePeople, undoManager: undoManager)
    }

    /// Adds the person with this name to a task, creating them when there is none (one undo
    /// step). Returns the person; `nil` for an empty name.
    @discardableResult
    public func addPerson(named name: String, toTask taskID: UUID, undoManager: UndoManager?) throws -> Person? {
        guard try repository.task(id: taskID) != nil, let (person, created) = try findOrMakePerson(name) else { return nil }
        guard created else {
            try addPerson(id: person.id, toTask: taskID, undoManager: undoManager)
            return person
        }
        try apply(
            [.insertPerson(person), .linkTaskPerson(taskID: taskID, personID: person.id, at: timestamp())],
            action: .changePeople,
            undoManager: undoManager
        )
        return person
    }

    /// Takes a person off a task. The person stays in the list (P1).
    public func removePerson(id personID: UUID, fromTask taskID: UUID, undoManager: UndoManager?) throws {
        guard let link = try repository.personLinks(ofTask: taskID).first(where: { $0.personID == personID }) else { return }
        try apply([.unlinkTaskPerson(taskID: taskID, personID: personID, at: link.at)], action: .changePeople, undoManager: undoManager)
    }

    // MARK: - Notes

    /// Adds an existing person to a note; nothing happens when they are on it already.
    public func addPerson(id personID: UUID, toNote noteID: UUID, undoManager: UndoManager?) throws {
        guard try repository.note(id: noteID) != nil, try repository.person(id: personID) != nil,
              try !repository.personLinks(ofNote: noteID).contains(where: { $0.personID == personID }) else { return }
        try apply([.linkNotePerson(noteID: noteID, personID: personID, at: timestamp())], action: .changePeople, undoManager: undoManager)
    }

    /// Adds the person with this name to a note, creating them when there is none (one undo step).
    @discardableResult
    public func addPerson(named name: String, toNote noteID: UUID, undoManager: UndoManager?) throws -> Person? {
        guard try repository.note(id: noteID) != nil, let (person, created) = try findOrMakePerson(name) else { return nil }
        guard created else {
            try addPerson(id: person.id, toNote: noteID, undoManager: undoManager)
            return person
        }
        try apply(
            [.insertPerson(person), .linkNotePerson(noteID: noteID, personID: person.id, at: timestamp())],
            action: .changePeople,
            undoManager: undoManager
        )
        return person
    }

    /// Takes a person off a note. The person stays in the list (P1).
    public func removePerson(id personID: UUID, fromNote noteID: UUID, undoManager: UndoManager?) throws {
        guard let link = try repository.personLinks(ofNote: noteID).first(where: { $0.personID == personID }) else { return }
        try apply([.unlinkNotePerson(noteID: noteID, personID: personID, at: link.at)], action: .changePeople, undoManager: undoManager)
    }

    // MARK: - Internals

    /// The changes that take everyone off a task before it is deleted, so undo puts them back.
    func personUnlinks(ofTask taskID: UUID) throws -> [DataChange] {
        try repository.personLinks(ofTask: taskID).map {
            .unlinkTaskPerson(taskID: taskID, personID: $0.personID, at: $0.at)
        }
    }

    /// The changes that take everyone off a note before it is deleted.
    func personUnlinks(ofNote noteID: UUID) throws -> [DataChange] {
        try repository.personLinks(ofNote: noteID).map {
            .unlinkNotePerson(noteID: noteID, personID: $0.personID, at: $0.at)
        }
    }

    /// The person with this name, or a new one to insert (`created`); `nil` for an empty name.
    private func findOrMakePerson(_ name: String) throws -> (Person, created: Bool)? {
        guard let cleaned = ItemName.cleaned(name) else { return nil }
        if let existing = try repository.person(nameKey: ItemName.key(cleaned)) {
            return (existing, false)
        }
        return (Person(name: cleaned, createdAt: timestamp()), true)
    }
}
