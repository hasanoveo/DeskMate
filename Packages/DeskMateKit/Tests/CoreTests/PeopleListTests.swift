import Core
import Foundation
import Testing

/// The people popup's list and the people group of the ⌘K palette (plan 029, A4–A5).
@Suite struct PeopleListTests {
    static let date = Date(timeIntervalSince1970: 1_795_687_200)
    static let locale = Locale(identifier: "az")

    let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: date)
    let kamran = Person(name: "Kamran Quliyev", createdAt: date)
    let nigar = Person(name: "Nigar Səfərova", email: "nigar@example.com", createdAt: date)

    var library: TaskLibrary { TaskLibrary(people: [leyla, kamran, nigar]) }

    func rows(_ text: String) -> [PeopleListRow] {
        PeopleList.rows(text: text, library: library, locale: Self.locale)
    }

    @Test func everyoneAlphabeticallyWhenNothingIsTyped() {
        #expect(rows("") == [.person(kamran.id), .person(leyla.id), .person(nigar.id)])
        #expect(rows("   ") == rows(""))
        #expect(PeopleList.rows(text: "", library: .empty, locale: Self.locale).isEmpty)
    }

    @Test func typingNarrowsByNameOrAddressAndOffersANewName() {
        #expect(rows("sefer") == [.person(nigar.id), .create("sefer")])
        #expect(rows("example") == [.person(leyla.id), .person(nigar.id), .create("example")])
        #expect(rows("  Aysel   Məmmədova ") == [.create("Aysel Məmmədova")])
    }

    @Test func aNameThatIsTakenIsNotOfferedAgain() {
        #expect(rows("leyla eliyeva") == [.person(leyla.id)])
        #expect(rows("Kamran Quliyev") == [.person(kamran.id)])
    }

    @Test func thePaletteShowsMatchingPeopleAfterNotes() {
        let found = PaletteResults.make(
            text: "leyla",
            hits: [],
            library: library,
            sectionTitle: { _ in "" },
            commands: [(.showPeople, "Şəxslər")],
            locale: Self.locale
        )
        #expect(found.groups.map(\.kind) == [.people])
        #expect(found.items == [.person(leyla.id)])

        let command = PaletteResults.make(
            text: "şəxs",
            hits: [],
            library: library,
            sectionTitle: { _ in "" },
            commands: [(.showPeople, "Şəxslər")],
            locale: Self.locale
        )
        #expect(command.items == [.command(.showPeople)])
        // The command is a general one: it is offered with an empty field.
        let empty = PaletteResults.make(
            text: "",
            hits: [],
            library: library,
            sectionTitle: { _ in "" },
            commands: [(.showPeople, "Şəxslər")],
            locale: Self.locale
        )
        #expect(empty.items.contains(.command(.showPeople)))
    }
}
