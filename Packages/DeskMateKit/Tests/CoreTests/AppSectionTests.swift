import Testing
@testable import Core

@Suite struct AppSectionTests {
    @Test func sidebarOrder() {
        #expect(AppSection.allCases == [.today, .upcoming, .all, .completed, .notes, .graph])
    }

    @Test func rawValuesAreStable() {
        // Raw values are persisted (restored selection); changing them breaks restoration.
        #expect(AppSection.allCases.map(\.rawValue) == ["today", "upcoming", "all", "completed", "notes", "graph"])
    }

    @Test func taskSectionsMapToTaskViews() {
        #expect(AppSection.allCases.map(\.taskView) == [.today, .upcoming, .all, .completed, nil, nil])
    }
}
