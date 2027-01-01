import AppKit
import Core
import Foundation
import os
import Storage
import WidgetKit

/// The app's side of the widgets (plan 032, V12): it writes the snapshot of tasks and notes to the
/// app group folder whenever they change, and carries out the completions the widgets queue.
///
/// Without a certificate there is no app group (V20, V21): the folder is then the app's own, the
/// widgets cannot see it, and nothing else changes.
@MainActor
final class WidgetBridge {
    /// The one bridge; the Darwin notification's callback finds it here.
    private(set) static weak var shared: WidgetBridge?

    private let store: TaskStore
    private let settings: SettingsStore
    /// The main window's writer: its undo manager takes the "External Change" steps.
    private let writer: AppAgentWriter
    private let group: String
    private let groupFolder: URL?
    private var pendingWrite: Task<Void, Never>?
    /// What was last written, so an unchanged snapshot does not wake the widgets.
    private var written: Data?

    /// How long changes gather before the snapshot is written: typing in a note changes it often.
    static let gatherDelay: Duration = .seconds(1)

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "widgets")

    init(store: TaskStore, settings: SettingsStore, writer: AppAgentWriter) {
        self.store = store
        self.settings = settings
        self.writer = writer
        group = Bundle.main.object(forInfoDictionaryKey: WidgetShared.appGroupKey) as? String ?? ""
        groupFolder = group.isEmpty ? nil : FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        Self.shared = self
        guard groupFolder != nil else { return }
        applyCompletions()
        observeChanges()
        observeWidgets()
    }

    // MARK: - Snapshot

    /// Writes the snapshot again whenever the library or the language changes.
    private func observeChanges() {
        withObservationTracking {
            _ = store.library
            _ = store.hasLoaded
            _ = settings.language
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.scheduleWrite()
                self?.observeChanges()
            }
        }
        scheduleWrite(after: .zero)
    }

    private func scheduleWrite(after delay: Duration = gatherDelay) {
        guard store.hasLoaded, let groupFolder else { return }
        pendingWrite?.cancel()
        pendingWrite = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            let library = store.library
            let locale = settings.language.locale
            // Notes' text is read off the main thread: a note may be long, and there may be many.
            let data = await Task.detached(priority: .utility) {
                try? WidgetSnapshot.make(library: library, locale: locale).encoded()
            }.value
            guard !Task.isCancelled, let data, data != written else { return }
            do {
                try FileManager.default.createDirectory(at: groupFolder, withIntermediateDirectories: true)
                try data.write(to: groupFolder.appending(path: WidgetSnapshot.fileName), options: .atomic)
                written = data
                WidgetCenter.shared.reloadAllTimelines()
                Self.logger.notice("Widget snapshot written: \(data.count, privacy: .public) bytes")
            } catch {
                Self.logger.error("Writing the widget snapshot failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Completions

    /// Listens for the widgets' requests: the extension posts a Darwin notification after queuing
    /// one, and the app looks again whenever it becomes active, in case one was missed.
    private func observeWidgets() {
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in
                Task { @MainActor in WidgetBridge.shared?.applyCompletions() }
            },
            WidgetShared.changedNotification(group: group) as CFString, nil, .deliverImmediately
        )
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { WidgetBridge.shared?.applyCompletions() }
        }
    }

    /// Completes the tasks the widgets asked for, each as its own "External Change" undo step
    /// (V4). A deleted or already completed task is passed over; its reminder goes with the
    /// completion, as when the user completes it in the app.
    func applyCompletions() {
        guard let groupFolder else { return }
        let queue = WidgetCompletionQueue(groupFolder: groupFolder)
        let requested = queue.pending()
        guard !requested.isEmpty else { return }
        let actionName = String(localized: TaskAction.externalChanges.undoName)
        for id in WidgetCompletionQueue.toComplete(requested, in: store.libraryNow()) {
            let batch = UndoBatch()
            do {
                try store.editor.setCompleted(true, id: id, undoManager: batch.recorder)
                batch.register(on: writer.undoManager, actionName: actionName)
            } catch {
                Self.logger.error("Completing a task from a widget failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        queue.remove(requested)
        Self.logger.notice("Widget requests: \(requested.count, privacy: .public), applied as asked")
    }
}
