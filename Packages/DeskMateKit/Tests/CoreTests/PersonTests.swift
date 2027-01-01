import Core
import Foundation
import Testing

/// A person's mail address and the people helpers of the library (plan 029, A1).
@Suite struct PersonTests {
    @Test(arguments: [
        ("", ""),
        ("   ", ""),
        (" leyla@example.com ", "leyla@example.com"),
        ("a.b@mail.example.org", "a.b@mail.example.org"),
    ])
    func addressesThatAreKept(_ text: String, _ stored: String) {
        #expect(PersonEmail.cleaned(text) == stored)
    }

    @Test(arguments: ["leyla", "leyla@", "@example.com", "leyla@example", "le yla@example.com", "a@b@example.com", "a@.com", "a@example."])
    func addressesThatAreNot(_ text: String) {
        #expect(PersonEmail.cleaned(text) == nil)
    }

    @Test func namesAreComparedFolded() {
        let date = Date(timeIntervalSince1970: 0)
        #expect(Person(name: "Səfərova", createdAt: date).nameKey == Person(name: "seferova", createdAt: date).nameKey)
    }

    @Test func peopleAreSortedInTheLanguagesOrder() {
        let date = Date(timeIntervalSince1970: 0)
        let library = TaskLibrary(people: ["Zaur", "Çingiz", "Cavid", "Əli", "Elmar"].map { Person(name: $0, createdAt: date) })
        #expect(library.sortedPeople(locale: Locale(identifier: "az")).map(\.name) == ["Cavid", "Çingiz", "Elmar", "Əli", "Zaur"])
    }
}
