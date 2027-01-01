import Foundation

/// A row of the people popup's list (plan 029, A4).
public enum PeopleListRow: Hashable, Sendable {
    case person(UUID)
    /// Creates a person with the typed name, then opens them.
    case create(String)
}

/// What the people popup lists for the text typed so far (plan 029, A4).
public enum PeopleList {
    /// Everyone in alphabetical order; once something is typed, those whose name or mail
    /// address matches it, and last a row that creates the typed name when nobody has it.
    public static func rows(text: String, library: TaskLibrary, locale: Locale) -> [PeopleListRow] {
        let everyone = library.sortedPeople(locale: locale)
        guard let name = ItemName.cleaned(text) else { return everyone.map { .person($0.id) } }
        let matching = SearchQuery(text).map { query in
            everyone.filter { query.matches($0.name) || query.matches($0.email) }
        } ?? []
        let key = ItemName.key(name)
        let isTaken = everyone.contains { $0.nameKey == key }
        return matching.map { .person($0.id) } + (isTaken ? [] : [.create(name)])
    }
}
