import Foundation

// MARK: - People (plan 029)

extension TaskLibrary {
    /// How many recently used people the picker shows above the rest (P3).
    public static let recentPeopleCount = 5

    public func person(id: UUID) -> Person? {
        people.first { $0.id == id }
    }

    /// Everyone in alphabetical order, by the rules of `locale`.
    public func sortedPeople(locale: Locale) -> [Person] {
        people.sorted { Self.alphabetical($0, $1, locale: locale) }
    }

    /// Everyone in the order the picker offers them when nothing is typed (P3): the people
    /// added to a task or a note most recently first (at most `count`), then the rest in
    /// alphabetical order.
    public func peopleForPicking(locale: Locale, recent count: Int = recentPeopleCount) -> [Person] {
        let recent = people
            .filter { personLinkedAt[$0.id] != nil }
            .sorted { lhs, rhs in
                let left = personLinkedAt[lhs.id] ?? .distantPast
                let right = personLinkedAt[rhs.id] ?? .distantPast
                return left != right ? left > right : lhs.id.uuidString < rhs.id.uuidString
            }
            .prefix(count)
        let recentIDs = Set(recent.map(\.id))
        return Array(recent) + sortedPeople(locale: locale).filter { !recentIDs.contains($0.id) }
    }

    /// A task's people in alphabetical order.
    public func people(ofTask taskID: UUID, locale: Locale) -> [Person] {
        let ids = personIDsByTask[taskID] ?? []
        return ids.isEmpty ? [] : sortedPeople(locale: locale).filter { ids.contains($0.id) }
    }

    /// A note's people in alphabetical order.
    public func people(ofNote noteID: UUID, locale: Locale) -> [Person] {
        let ids = personIDsByNote[noteID] ?? []
        return ids.isEmpty ? [] : sortedPeople(locale: locale).filter { ids.contains($0.id) }
    }

    /// Every task a person is on, open or not, oldest first; views sort them.
    public func tasks(ofPerson personID: UUID) -> [TaskItem] {
        tasks.filter { personIDsByTask[$0.id]?.contains(personID) == true }
    }

    /// The open tasks a person is on — the number in the people list (A2).
    public func openTaskCount(ofPerson personID: UUID) -> Int {
        tasks.count { !$0.isCompleted && personIDsByTask[$0.id]?.contains(personID) == true }
    }

    /// The notes a person is on, most recently changed first.
    public func notes(ofPerson personID: UUID) -> [Note] {
        sortedNotes.filter { personIDsByNote[$0.id]?.contains(personID) == true }
    }

    /// The mail addresses of a task's people, for "Send by Mail…" (P5): those who have one, in
    /// the order of their names, each address once.
    public func mailAddresses(ofTask taskID: UUID, locale: Locale) -> [String] {
        Self.addresses(of: people(ofTask: taskID, locale: locale))
    }

    /// The mail addresses of a note's people, like a task's.
    public func mailAddresses(ofNote noteID: UUID, locale: Locale) -> [String] {
        Self.addresses(of: people(ofNote: noteID, locale: locale))
    }

    private static func addresses(of people: [Person]) -> [String] {
        var seen = Set<String>()
        return people.map(\.email).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Whether a person is on any task or note.
    public func isUsed(person personID: UUID) -> Bool {
        personIDsByTask.values.contains { $0.contains(personID) } || personIDsByNote.values.contains { $0.contains(personID) }
    }

    private static func alphabetical(_ lhs: Person, _ rhs: Person, locale: Locale) -> Bool {
        switch lhs.name.compare(rhs.name, options: [.caseInsensitive], range: nil, locale: locale) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
