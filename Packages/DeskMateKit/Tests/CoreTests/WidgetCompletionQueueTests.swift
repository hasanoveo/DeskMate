import Foundation
import Testing
@testable import Core

@Suite struct WidgetCompletionQueueTests {
    let groupFolder = FileManager.default.temporaryDirectory
        .appending(path: "WidgetCompletionQueueTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    var queue: WidgetCompletionQueue { WidgetCompletionQueue(groupFolder: groupFolder) }

    @Test func anEmptyQueueHasNothing() {
        #expect(queue.pending().isEmpty)
    }

    @Test func theSameTaskTwiceIsOneRequest() throws {
        defer { try? FileManager.default.removeItem(at: groupFolder) }
        let first = UUID(), second = UUID()
        try queue.add(first)
        try queue.add(second)
        try queue.add(first)
        #expect(Set(queue.pending()) == [first, second])
        #expect(queue.pending().count == 2)
    }

    @Test func removedRequestsAreGoneSoNothingIsAppliedTwice() throws {
        defer { try? FileManager.default.removeItem(at: groupFolder) }
        let id = UUID()
        try queue.add(id)
        queue.remove(queue.pending())
        #expect(queue.pending().isEmpty)
    }

    @Test func otherFilesAreNotRequestsAndAreRemoved() throws {
        defer { try? FileManager.default.removeItem(at: groupFolder) }
        let id = UUID()
        try queue.add(id)
        let stray = queue.folder.appending(path: "notes.txt")
        try Data("x".utf8).write(to: stray)
        #expect(queue.pending() == [id])
        #expect(!FileManager.default.fileExists(atPath: stray.path))
    }

    @Test func deletedAndCompletedTasksArePassedOver() {
        let now = Date(timeIntervalSince1970: 1_795_687_200)
        let open = TaskItem(title: "Open", createdAt: now)
        let done = TaskItem(title: "Done", completedAt: now, createdAt: now)
        let library = TaskLibrary(tasks: [open, done])
        let requested = [UUID(), done.id, open.id, open.id]
        #expect(WidgetCompletionQueue.toComplete(requested, in: library) == [open.id])
    }
}
