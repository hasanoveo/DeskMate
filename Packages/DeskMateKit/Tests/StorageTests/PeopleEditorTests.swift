import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// People through the editor (plan 029, A1): the list, adding them to tasks and notes, and
/// what deleting does — each one undo step.
extension NoteEditorTests {
    static let locale = Locale(identifier: "az")

    func makePerson(_ name: String, email: String = "") throws -> Person {
        try #require(try step { try editor.createPerson(name: name, email: email, undoManager: undo) })
    }

    @Test func aPersonIsCreatedOnceByName() throws {
        let created = try expectUndoRedo("createPerson") {
            try editor.createPerson(name: "  Leyla   Əliyeva ", email: " leyla@example.com ", undoManager: undo)
        }
        let leyla = try #require(created.people.first)
        #expect(leyla.name == "Leyla Əliyeva")
        #expect(leyla.email == "leyla@example.com")

        // The same name, written otherwise, is the same person (P10); nothing new is stored.
        let again = try editor.createPerson(name: "leyla eliyeva", undoManager: undo)
        #expect(again == leyla)
        #expect(try repository.library().people == [leyla])
        #expect(try editor.createPerson(name: "   ", undoManager: undo) == nil)
        #expect(throws: InvalidEmailError()) {
            try editor.createPerson(name: "Kamran", email: "kamran@", undoManager: undo)
        }
        #expect(try repository.library().people == [leyla])
    }

    @Test func aPersonIsRenamedAndGetsAnAddress() throws {
        let leyla = try makePerson("Leyla")
        let kamran = try makePerson("Kamran")
        let renamed = try expectUndoRedo("editPerson") {
            try editor.renamePerson(id: leyla.id, to: "Leyla Əliyeva", undoManager: undo)
        }
        #expect(renamed.person(id: leyla.id)?.name == "Leyla Əliyeva")
        #expect(throws: NameTakenError(name: "Kamran")) {
            try editor.renamePerson(id: leyla.id, to: "kamran", undoManager: undo)
        }

        let withMail = try expectUndoRedo("editPerson") {
            try editor.setEmail("kamran@example.com", ofPerson: kamran.id, undoManager: undo)
        }
        #expect(withMail.person(id: kamran.id)?.email == "kamran@example.com")
        #expect(throws: InvalidEmailError()) {
            try editor.setEmail("kamran example.com", ofPerson: kamran.id, undoManager: undo)
        }
        let withoutMail = try expectUndoRedo("editPerson") {
            try editor.setEmail("  ", ofPerson: kamran.id, undoManager: undo)
        }
        #expect(withoutMail.person(id: kamran.id)?.hasEmail == false)
    }

    @Test func peopleAreAddedToATaskAndTakenOff() throws {
        let task = try makeTask()
        let leyla = try makePerson("Leyla")
        let added = try expectUndoRedo("changePeople") {
            try editor.addPerson(id: leyla.id, toTask: task.id, undoManager: undo)
        }
        #expect(added.people(ofTask: task.id, locale: Self.locale) == [leyla])
        // A task's people do not move it in the list.
        #expect(added.task(id: task.id) == task)

        // A new name creates the person and adds them in one step.
        let created = try expectUndoRedo("changePeople") {
            try editor.addPerson(named: "Kamran", toTask: task.id, undoManager: undo)
        }
        #expect(created.people(ofTask: task.id, locale: Self.locale).map(\.name) == ["Kamran", "Leyla"])

        // Adding again changes nothing.
        try editor.addPerson(id: leyla.id, toTask: task.id, undoManager: undo)
        #expect(try repository.library() == created)

        // Taken off, the person stays in the list (P1).
        let removed = try expectUndoRedo("changePeople") {
            try editor.removePerson(id: leyla.id, fromTask: task.id, undoManager: undo)
        }
        #expect(removed.people(ofTask: task.id, locale: Self.locale).map(\.name) == ["Kamran"])
        #expect(removed.person(id: leyla.id) == leyla)
    }

    @Test func peopleAreAddedToANoteAndTakenOff() throws {
        let note = try makeNote()
        let added = try expectUndoRedo("changePeople") {
            try editor.addPerson(named: "Nigar", toNote: note.id, undoManager: undo)
        }
        let nigar = try #require(added.people.first)
        #expect(added.people(ofNote: note.id, locale: Self.locale) == [nigar])
        #expect(added.notes(ofPerson: nigar.id).map(\.id) == [note.id])
        #expect(added.note(id: note.id)?.updatedAt == note.updatedAt)

        let removed = try expectUndoRedo("changePeople") {
            try editor.removePerson(id: nigar.id, fromNote: note.id, undoManager: undo)
        }
        #expect(removed.personIDsByNote.isEmpty)
        #expect(removed.people == [nigar])
    }

    @Test func deletingAPersonTakesThemOffEverythingAndUndoBringsItBack() throws {
        let task = try makeTask()
        let note = try makeNote()
        let leyla = try makePerson("Leyla")
        try step { try editor.addPerson(id: leyla.id, toTask: task.id, undoManager: undo) }
        try step { try editor.addPerson(id: leyla.id, toNote: note.id, undoManager: undo) }

        let deleted = try expectUndoRedo("deletePerson") {
            try editor.deletePerson(id: leyla.id, undoManager: undo)
        }
        #expect(deleted.people.isEmpty)
        #expect(deleted.personIDsByTask.isEmpty && deleted.personIDsByNote.isEmpty)
        #expect(deleted.tasks == [task])
        #expect(deleted.notes.map(\.id) == [note.id])
    }

    @Test func deletingATaskOrANoteKeepsThePersonAndUndoPutsThemBack() throws {
        let task = try makeTask()
        let note = try makeNote()
        let leyla = try makePerson("Leyla")
        try step { try editor.addPerson(id: leyla.id, toTask: task.id, undoManager: undo) }
        try step { try editor.addPerson(id: leyla.id, toNote: note.id, undoManager: undo) }

        let withoutTask = try expectUndoRedo("delete") { try editor.delete(id: task.id, undoManager: undo) }
        #expect(withoutTask.people == [leyla])
        #expect(withoutTask.personIDsByTask.isEmpty)

        let withoutNote = try expectUndoRedo("deleteNote") { try editor.deleteNote(id: note.id, undoManager: undo) }
        #expect(withoutNote.people == [leyla])
        #expect(withoutNote.personIDsByNote.isEmpty)
    }

    @Test func deletingSeveralNotesTakesTheirPeopleOff() throws {
        let first = try makeNote("First")
        let second = try makeNote("Second")
        let leyla = try makePerson("Leyla")
        try step { try editor.addPerson(id: leyla.id, toNote: first.id, undoManager: undo) }
        try step { try editor.addPerson(id: leyla.id, toNote: second.id, undoManager: undo) }
        let deleted = try expectUndoRedo("deleteNotes") {
            try editor.deleteNotes(ids: [first.id, second.id], undoManager: undo)
        }
        #expect(deleted.notes.isEmpty)
        #expect(deleted.people == [leyla])
    }

    @Test func aBlankNoteWithAPersonIsKept() throws {
        let blank = try editor.createNote()
        let leyla = try makePerson("Leyla")
        try step { try editor.addPerson(id: leyla.id, toNote: blank.id, undoManager: undo) }
        #expect(try editor.leaveNote(id: blank.id, editedFrom: nil, undoManager: undo) == false)
        #expect(try editor.discardBlankNotes() == 0)
        #expect(try repository.note(id: blank.id) != nil)
    }

    @Test func thePickerOffersRecentlyUsedPeopleFirst() throws {
        let task = try makeTask()
        for name in ["Zaur", "Aynur", "Murad", "Bəxtiyar"] { try makePerson(name) }
        let library = try repository.library()
        let zaur = try #require(library.people.first { $0.name == "Zaur" })
        let murad = try #require(library.people.first { $0.name == "Murad" })
        try step { try editor.addPerson(id: murad.id, toTask: task.id, undoManager: undo) }
        try step { try editor.addPerson(id: zaur.id, toTask: task.id, undoManager: undo) }

        let picking = try repository.library().peopleForPicking(locale: Self.locale)
        #expect(picking.map(\.name) == ["Zaur", "Murad", "Aynur", "Bəxtiyar"])

        // Undoing the removal of a link gives back its time, so the order stays.
        try step { try editor.removePerson(id: murad.id, fromTask: task.id, undoManager: undo) }
        undo.undo()
        #expect(try repository.library().peopleForPicking(locale: Self.locale).map(\.name) == ["Zaur", "Murad", "Aynur", "Bəxtiyar"])
    }

    @Test func personCountsAndListsFollowTheLinks() throws {
        let open = try makeTask("Open")
        let done = try makeTask("Done")
        let leyla = try makePerson("Leyla")
        try step { try editor.addPerson(id: leyla.id, toTask: open.id, undoManager: undo) }
        try step { try editor.addPerson(id: leyla.id, toTask: done.id, undoManager: undo) }
        try step { try editor.setCompleted(true, id: done.id, undoManager: undo) }
        let library = try repository.library()
        #expect(library.openTaskCount(ofPerson: leyla.id) == 1)
        #expect(library.tasks(ofPerson: leyla.id).map(\.title) == ["Open", "Done"])
        #expect(library.isUsed(person: leyla.id))
    }
}

/// The people tables (plan 029, A1).
@Suite struct PeopleTableTests {
    @Test func anOlderDatabaseIsUpgradedWithoutPeople() throws {
        let queue = try DatabaseQueue()
        let old = try AppDatabase(queue, migrations: Migration.all.filter { $0.identifier != "v14-add-people" })
        let task = TaskItem(title: "Köhnə task", createdAt: Date(timeIntervalSince1970: 1_795_687_200))
        try TaskRepository(old).apply([.insertTask(task)])

        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations().last == "v14-add-people")
        let library = try TaskRepository(upgraded).library()
        #expect(library.tasks == [task])
        #expect(library.people.isEmpty)
    }

    @Test func aLinkNeedsBothSidesAndANameIsUnique() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let date = Date(timeIntervalSince1970: 1_795_687_200)
        let person = Person(name: "Leyla", createdAt: date)
        try repository.apply([.insertPerson(person)])
        #expect(throws: (any Error).self) {
            try repository.apply([.linkTaskPerson(taskID: UUID(), personID: person.id, at: date)])
        }
        #expect(throws: (any Error).self) {
            try repository.apply([.insertPerson(Person(name: "LEYLA", createdAt: date))])
        }
        #expect(try repository.library().people == [person])
    }
}
