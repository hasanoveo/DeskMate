import Core
import Foundation

/// What the agent's tools read: the user's tasks and notes as they are now.
public struct AgentSnapshot: Sendable {
    public var library: TaskLibrary
    public var now: Date
    /// The Mac's time zone: days and "today" follow it, as in the app's own views.
    public var timeZone: TimeZone
    /// The interface language: names are sorted in it.
    public var locale: Locale

    public init(library: TaskLibrary, now: Date, timeZone: TimeZone = .current, locale: Locale = .current) {
        self.library = library
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
    }

    var rules: TaskViewRules { TaskViewRules(timeZone: timeZone) }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// Where the agent's data comes from. The app reads its live library and the search index; tests
/// pass an invented library.
public protocol AgentDataSource: Sendable {
    func snapshot() async -> AgentSnapshot
    /// Tasks and notes that match `query`, best first (the app's own search, plan 004).
    func search(_ query: SearchQuery, taskLimit: Int, noteLimit: Int) async throws -> [SearchHit]
}
