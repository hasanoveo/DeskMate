import AppKit
import Core
import DesignSystem
import Foundation
import os
import Storage
import SwiftUI

/// Live task data for the main window: every task from the database, the current
/// time for view rules, and the editor through which all changes go (T4, T5).
@MainActor
@Observable
final class TaskStore {
    /// Tasks, projects, tags and subtasks, kept up to date with the database (T9).
    private(set) var library: TaskLibrary = .empty
    /// Whether the library has been read once; until then a stored project or tag
    /// selection is not checked against it.
    private(set) var hasLoaded = false
    /// The time the views are computed for. Refreshed every minute and when the day,
    /// clock or time zone changes, or the Mac wakes up.
    private(set) var now: Date = .now
    /// Whether reading tasks failed; the list then shows the data error line.
    private(set) var loadFailed = false
    /// Tasks just completed or reopened, with their previous `completedAt`. They stay in
    /// their list for a moment (DESIGN.md §3: a completed task fades out calmly), so a
    /// misclick can still be seen and reverted.
    private(set) var lingering: [UUID: Date?] = [:]

    let editor: TaskEditor
    /// The full-text index (⌘K palette).
    let search: SearchRepository
    /// Where each note was being read (plan 019).
    let readingPositions: NoteReadingPositions

    @ObservationIgnored private let repository: TaskRepository
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var notificationTokens: [any NSObjectProtocol] = []

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "tasks")

    init(database: AppDatabase) {
        repository = TaskRepository(database)
        search = SearchRepository(database)
        readingPositions = NoteReadingPositions(database)
        editor = TaskEditor(repository: repository, actionName: { String(localized: $0.undoName) })
        // Empty notes left behind, for example when the app quit with a new note open (T7).
        _ = try? editor.discardBlankNotes()
        // Files no text points to any more (plan 016): there is no undo history yet to bring one back.
        _ = try? AttachmentRepository(database).removeUnused()
        observeTasks()
        observeTime()
    }

    var rules: TaskViewRules { TaskViewRules(timeZone: .current) }

    /// The library as the database has it this moment. `library` follows the database a moment
    /// later; the agent reads its own writes right after making them (plan 010, step 9).
    func libraryNow() -> TaskLibrary {
        (try? repository.library()) ?? library
    }

    /// Every task, oldest first.
    var tasks: [TaskItem] { library.tasks }

    /// Open tasks due today or overdue: the sidebar counter.
    var todayCount: Int { rules.todayCount(tasks, now: now) }

    /// Tasks as the lists should place them: lingering tasks keep their previous state.
    var placedTasks: [TaskItem] {
        guard !lingering.isEmpty else { return tasks }
        return tasks.map { task in
            guard let previous = lingering[task.id] else { return task }
            var placed = task
            placed.completedAt = previous
            return placed
        }
    }

    func task(id: UUID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    // MARK: - Notes

    func note(id: UUID) -> Note? {
        library.note(id: id)
    }

    /// The note as it is stored right now; the library follows a moment later.
    func storedNote(id: UUID) -> Note? {
        try? repository.note(id: id)
    }

    /// The name of a note's project, when it has one.
    func projectName(of note: Note) -> String? {
        note.projectID.flatMap { library.project(id: $0) }?.name
    }

    /// Creates an empty note for the user to type in, in a project when given. It joins the
    /// library at once, so it can be selected before the database reports the change.
    func createNote(projectID: UUID? = nil) -> Note? {
        do {
            let note = try editor.createNote(projectID: projectID)
            library.notes.append(note)
            return note
        } catch {
            Self.logger.error("Creating a note failed: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }

    // MARK: - Completion

    /// How long a completed or reopened task stays in its list before leaving.
    static let lingerDuration: Duration = .seconds(1)

    /// Completes an open task or reopens a completed one. Toggling again while the task
    /// still lingers puts it back as it was.
    func toggleCompleted(id: UUID, undoManager: UndoManager?, reduceMotion: Bool) {
        guard let task = task(id: id) else { return }
        do {
            if let previous = lingering[id] {
                lingering[id] = nil
                try editor.setCompleted(previous != nil, id: id, undoManager: undoManager)
                return
            }
            lingering[id] = task.completedAt
            try editor.setCompleted(!task.isCompleted, id: id, undoManager: undoManager)
        } catch {
            lingering[id] = nil
            Self.logger.error("Changing completion failed: \(error.localizedDescription, privacy: .private)")
            return
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.lingerDuration)
            withAnimation(Motion.animation(Motion.standard, reduceMotion: reduceMotion)) {
                _ = self?.lingering.removeValue(forKey: id)
            }
        }
    }

    // MARK: - Updates

    private func observeTasks() {
        let updates = repository.libraryUpdates()
        observation = Task { [weak self] in
            do {
                for try await library in updates {
                    self?.library = library
                    self?.hasLoaded = true
                }
            } catch {
                Self.logger.error("Reading tasks failed: \(error.localizedDescription, privacy: .private)")
                self?.loadFailed = true
            }
        }
    }

    private func observeTime() {
        // Fire on each new minute so time-based deadlines turn overdue on time.
        let interval: TimeInterval = 60
        let nextMinute = Date(timeIntervalSinceReferenceDate: (Date.timeIntervalSinceReferenceDate / interval).rounded(.up) * interval)
        let timer = Timer(fire: nextMinute, interval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTime() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer

        let center = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            notificationTokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshTime() }
            })
        }
        notificationTokens.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTime() }
        })
    }

    private func refreshTime() {
        NSTimeZone.resetSystemTimeZone()
        now = .now
    }
}

extension EnvironmentValues {
    /// Task data for the main window; `nil` when the database could not be opened.
    @Entry var taskStore: TaskStore? = nil
}
