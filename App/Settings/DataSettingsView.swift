import AppKit
import Core
import DesignSystem
import os
import Storage
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Data (plan 006): a backup of everything in one file, a restore from such a
/// file, and an export as Markdown files. Each row is a name, a line of explanation and
/// one button; what was saved is outside the app, so the only trace here is the time of
/// the last backup.
///
/// A restore replaces all data, so it asks first (the one confirmation in this pane) and
/// keeps a copy of what was there; "Previous data" brings that copy back and is shown only
/// while there is one.
struct DataSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.appDatabase) private var database
    @Environment(\.taskStore) private var taskStore
    @Environment(\.agentMemoryStore) private var memoryStore
    @Environment(\.locale) private var locale
    /// Locked notes are exported only after Touch ID or the password (plan 015).
    @Environment(NoteLock.self) private var noteLock
    /// When the last backup was made, in seconds since 1970; 0 when there was none.
    @AppStorage(StateKey.lastBackupAt) private var lastBackupAt: Double = 0
    /// The row whose last attempt failed; cleared when the next one starts.
    @State private var failure: Failure?
    /// What is wrong with the file picked for a restore, in the interface language.
    @State private var restoreProblem: String?
    /// The backup that was checked and waits for the user's yes.
    @State private var pending: PendingRestore?
    /// When the copy of the data from before the last restore was made; `nil` without one.
    @State private var previousDataDate: Date?

    private enum Failure { case backup, export }

    /// A checked backup and where it came from.
    private struct PendingRestore {
        let candidate: DataRestore.Candidate
        /// Whether it is the copy from before the last restore ("Previous data").
        let isPreviousData: Bool
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "data")

    var body: some View {
        Form {
            if database == nil {
                Section {
                    Text("DeskMate couldn’t open its data. Try reopening the app.")
                }
            }

            Section {
                LabeledContent {
                    Button("Create…", action: createBackup)
                        .accessibilityLabel(Text("Create a backup"))
                } label: {
                    Text("Backup")
                    Text(backupDetails)
                }

                LabeledContent {
                    Button("Choose File…", action: chooseBackup)
                        .accessibilityLabel(Text("Choose a backup to restore"))
                } label: {
                    Text("Restore")
                    Text(restoreDetails)
                }

                if let previousDataDate {
                    LabeledContent {
                        Button("Bring Back…", action: choosePreviousData)
                            .accessibilityLabel(Text("Bring back the previous data"))
                    } label: {
                        Text("Previous data")
                        Text(string("As it was before the restore: \(LocalizedFormatting(locale: locale).recentMoment(previousDataDate))"))
                    }
                }
            }

            Section {
                LabeledContent {
                    Button("Export…", action: export)
                        .accessibilityLabel(Text("Export tasks and notes"))
                } label: {
                    Text("Export")
                    Text(exportDetails)
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .disabled(database == nil || taskStore == nil)
        .onAppear(perform: refreshPreviousData)
        // Replacing everything cannot be undone with ⌘Z: the one place this pane asks. The
        // dialog has no default button — Return does nothing, Escape cancels, and only a click
        // on "Restore" replaces the data. (Making Cancel the default takes Escape away from it.)
        .alert(
            Text(verbatim: pending?.isPreviousData == true
                ? string("Bring back the previous data?")
                : string("Replace all data with this backup?")),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { cancelRestore() } }),
            presenting: pending
        ) { pending in
            Button(role: .destructive) {
                restore(pending.candidate)
            } label: {
                Text(verbatim: string("restore.confirm"))
            }
            Button(role: .cancel) {
                cancelRestore()
            } label: {
                Text(verbatim: string("Cancel"))
            }
        } message: { pending in
            Text(verbatim: restoreMessage(for: pending.candidate))
        }
    }

    // MARK: - Texts

    /// The explanation, then the time of the last backup and what went wrong — each on its
    /// own line, each only when there is something to say.
    private var backupDetails: String {
        var lines = [string("All tasks and notes in one file, locked notes too. The file is not encrypted.")]
        if lastBackupAt > 0 {
            let moment = LocalizedFormatting(locale: locale).recentMoment(Date(timeIntervalSince1970: lastBackupAt))
            lines.append(string("Last backup: \(moment)"))
        }
        if failure == .backup { lines.append(string("The backup could not be saved.")) }
        return lines.joined(separator: "\n")
    }

    private var exportDetails: String {
        var lines = [string("Tasks and notes as Markdown files, to read in other apps.")]
        if failure == .export { lines.append(string("The export could not be saved.")) }
        return lines.joined(separator: "\n")
    }

    private var restoreDetails: String {
        var lines = [string("Replaces the current data with a backup.")]
        if let restoreProblem { lines.append(restoreProblem) }
        return lines.joined(separator: "\n")
    }

    /// What the backup holds and what happens to the current data.
    private func restoreMessage(for candidate: DataRestore.Candidate) -> String {
        let tasks = string("\(candidate.taskCount) tasks")
        let notes = string("\(candidate.noteCount) notes")
        return string("It has \(tasks) and \(notes). A copy of the current data is kept first. Undo history is cleared.")
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    // MARK: - Actions

    /// The system's save panel, as a sheet on the Settings window. The app writes only
    /// where the panel points (App Sandbox).
    private func savePanel(named name: String, type: UTType?, then save: @escaping (URL) -> Void) {
        let panel = NSSavePanel()
        if let type { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url { save(url) }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    private func createBackup() {
        guard let database else { return }
        failure = nil
        savePanel(named: ExportNames.backup(on: .now, locale: locale), type: DataFiles.backupType) { url in
            do {
                try DataBackup.write(database, to: url)
                lastBackupAt = Date.now.timeIntervalSince1970
            } catch {
                Self.logger.error("Writing a backup failed: \(error.localizedDescription, privacy: .private)")
                failure = .backup
            }
        }
    }

    /// Locked notes are exported in full, so their export asks for Touch ID or the password
    /// first; a cancelled check exports nothing (plan 015, Q3).
    private func export() {
        guard let taskStore else { return }
        failure = nil
        guard taskStore.library.notes.contains(where: \.isLocked) else { return chooseExportFolder(taskStore) }
        Task { @MainActor in
            if await noteLock.open() { chooseExportFolder(taskStore) }
        }
    }

    private func chooseExportFolder(_ taskStore: TaskStore) {
        savePanel(named: ExportNames.exportFolder(on: .now, locale: locale), type: nil) { url in
            // Built in the app's own temporary folder, then put in place in one step.
            let files = FileManager.default
            let work = files.temporaryDirectory.appending(path: "Export-\(UUID().uuidString)", directoryHint: .isDirectory)
            defer { try? files.removeItem(at: work) }
            do {
                try files.createDirectory(at: work, withIntermediateDirectories: true)
                let folder = work.appending(path: url.lastPathComponent, directoryHint: .isDirectory)
                // Files added to notes and tasks go into the export's files folder (plan 016).
                let attachments = database.map(AttachmentRepository.init)
                try MarkdownExport(library: taskStore.library, locale: locale, attachments: (try attachments?.allAttachments()) ?? [])
                    .write(to: folder) { try attachments?.data(id: $0) }
                try FileDelivery.place(folder, at: url)
            } catch {
                Self.logger.error("Writing an export failed: \(error.localizedDescription, privacy: .private)")
                failure = .export
            }
        }
    }

    // MARK: - Restore

    /// The system's open panel; the chosen file is only read, on a copy (T10).
    private func chooseBackup() {
        failure = nil
        restoreProblem = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [DataFiles.backupType]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url { inspect(url, isPreviousData: false) }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    private func choosePreviousData() {
        failure = nil
        restoreProblem = nil
        guard let url = try? DatabaseLocation.safetyCopyURL() else { return }
        inspect(url, isPreviousData: true)
    }

    /// Checks the file; a usable backup waits for the user's yes, anything else is said
    /// under the row.
    private func inspect(_ url: URL, isPreviousData: Bool) {
        do {
            pending = PendingRestore(candidate: try DataRestore.inspect(url), isPreviousData: isPreviousData)
        } catch let problem as BackupProblem {
            restoreProblem = switch problem {
            case .notABackup: string("This file is not a DeskMate backup.")
            case .newerVersion: string("This backup was made by a newer version of DeskMate.")
            case .damaged: string("This backup is damaged.")
            }
        } catch {
            Self.logger.error("Reading a backup failed: \(error.localizedDescription, privacy: .private)")
            restoreProblem = string("The file could not be read.")
        }
    }

    private func cancelRestore() {
        pending?.candidate.discard()
        pending = nil
    }

    /// Replaces all data with the candidate's. The main window first lets go of what is
    /// open — text being typed is stored into the data that is about to be copied aside —
    /// and afterwards its undo history is dropped: it describes rows that are gone.
    private func restore(_ candidate: DataRestore.Candidate) {
        pending = nil
        guard let database else { return }
        NotificationCenter.default.post(name: .dataWillBeReplaced, object: nil)
        Task { @MainActor in
            // The views that were open finish their own saving first.
            try? await Task.sleep(for: .milliseconds(300))
            defer { candidate.discard() }
            do {
                try DataRestore.restore(candidate, into: database, safetyCopyAt: try DatabaseLocation.safetyCopyURL())
                for window in NSApp.windows { window.undoManager?.removeAllActions() }
                // The memory comes back with the data (plan 011).
                memoryStore?.reload()
            } catch {
                Self.logger.error("Restoring failed: \(error.localizedDescription, privacy: .private)")
                restoreProblem = string("The data could not be restored. Nothing was changed.")
            }
            refreshPreviousData()
        }
    }

    /// Looks whether a copy from before a restore exists, and from when.
    private func refreshPreviousData() {
        let url = try? DatabaseLocation.safetyCopyURL()
        previousDataDate = url.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
    }
}

extension Notification.Name {
    /// Posted right before all data is replaced by a restore: whatever is open in the main
    /// window is closed and stored first.
    static let dataWillBeReplaced = Notification.Name("DeskMate.dataWillBeReplaced")
}

/// The kinds of files Settings → Data saves and opens.
enum DataFiles {
    /// A backup is an SQLite database file.
    static let backupType = UTType(filenameExtension: "sqlite") ?? .data
}
