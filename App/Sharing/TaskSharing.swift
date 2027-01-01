import AppKit
import Core
import Export
import os
import SwiftUI
import UniformTypeIdentifiers

/// Takes a task or a note (plan 017) out of the app (plan 006): as a PDF saved where the user
/// says, or into a new message of the user's mail app — the app itself never sends anything (D-004).
@MainActor
enum TaskSharing {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "sharing")

    /// The task as a document, as it is right now.
    static func document(for task: TaskItem, in library: TaskLibrary, settings: SettingsStore) -> TaskDocument {
        TaskDocument(task: task, library: library, linkedNotes: settings.pdfLinkedNotes, locale: settings.language.locale)
    }

    /// The document drawn on the system's default paper, with the logo mark from the bundle. Its
    /// images and the stored titles of its web addresses come from the database (plan 018).
    static func pdf(of document: TaskDocument) -> Data {
        TaskPDFRenderer(pageSize: paperSize, logo: logo, creator: appName)
            .render(document, assets: NoteEmbeds.shared.assets(for: document.embeds))
    }

    /// The document's file name without an extension.
    static func fileName(of document: TaskDocument, settings: SettingsStore) -> String {
        document.fileName(fallback: ExportNames.untitledTask(locale: settings.language.locale))
    }

    /// "Save as PDF…": the system's save panel as a sheet on the main window (T6). The app
    /// may write only where the panel points; nothing is shown when it worked — the file
    /// is the result. A file that could not be written is reported in a sheet (T14).
    static func savePDF(of task: TaskItem, in library: TaskLibrary, settings: SettingsStore) {
        savePDF(of: document(for: task, in: library, settings: settings), settings: settings)
    }

    /// A note as a document (plans 017, 018), as it is right now: its title and its text.
    static func document(for note: Note, settings: SettingsStore) -> TaskDocument {
        TaskDocument(note: note, locale: settings.language.locale)
    }

    /// "Save as PDF…" of any document.
    static func savePDF(of document: TaskDocument, settings: SettingsStore) {
        let data = pdf(of: document)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = fileName(of: document, settings: settings)
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let locale = settings.language.locale
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                logger.error("Saving a PDF failed: \(error.localizedDescription, privacy: .private)")
                reportUnsaved(url.lastPathComponent, in: locale)
            }
        }
        if let window = NSApp.mainWindow ?? NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    /// One sentence in a sheet: the command has no place in the window to say it (T14).
    static func reportUnsaved(_ name: String, in locale: Locale) {
        var message: LocalizedStringResource = "“\(name)” could not be saved."
        message.locale = locale
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: message)
        if let window = NSApp.mainWindow ?? NSApp.keyWindow {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    // MARK: - Mail

    /// Whether the system can open a new mail message; without it the command is disabled.
    static var canSendMail: Bool {
        #if DEBUG
        // A switch for checking the disabled state on a Mac that has a mail app.
        if UserDefaults.standard.bool(forKey: "debug.noMailService") { return false }
        #endif
        return NSSharingService(named: .composeEmail) != nil
    }

    /// "Send by Mail…": the mail app's new-message window with the task's title as the
    /// subject, its text as the body and its PDF attached (T7). The user sends it.
    static func sendByMail(_ task: TaskItem, in library: TaskLibrary, settings: SettingsStore) {
        sendByMail(
            document(for: task, in: library, settings: settings),
            to: library.mailAddresses(ofTask: task.id, locale: settings.language.locale),
            settings: settings
        )
    }

    /// "Send by Mail…" of any document: the text without Markdown marks, the PDF, and the files
    /// the text points to, each as an attachment of its own (plan 018). Images are in the PDF.
    /// `recipients` — the mail addresses of the task's or note's people (plan 029, P5) — fill "To".
    static func sendByMail(_ document: TaskDocument, to recipients: [String] = [], settings: SettingsStore) {
        guard let service = NSSharingService(named: .composeEmail) else { return }
        let name = fileName(of: document, settings: settings) + ".pdf"
        do {
            // Each message gets its own folder, so two tasks with one title never collide.
            let folder = shareFolder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: name, directoryHint: .notDirectory)
            try pdf(of: document).write(to: file, options: .atomic)
            var items: [Any] = [document.plainText, file]
            // Two files with one name — or a file named like the PDF — are numbered.
            var usedNames: Set<String> = []
            _ = MarkdownExport.uniqueFileName(name, used: &usedNames)
            for reference in document.files {
                guard let stored = NoteEmbeds.shared.file(reference.id) else { continue }
                let cleaned = FileName.cleaned(stored.name) ?? FileName.cleaned(reference.name) ?? reference.id.uuidString
                let copy = folder.appending(path: MarkdownExport.uniqueFileName(cleaned, used: &usedNames), directoryHint: .notDirectory)
                do {
                    try stored.data.write(to: copy, options: .atomic)
                    items.append(copy)
                } catch {
                    // The mail still opens with what could be written; the file is named in the text.
                    logger.error("Preparing a file for a mail failed: \(error.localizedDescription, privacy: .private)")
                }
            }
            service.subject = document.title
            service.recipients = recipients
            service.perform(withItems: items)
        } catch {
            logger.error("Preparing a mail attachment failed: \(error.localizedDescription, privacy: .private)")
            reportUnsaved(name, in: settings.language.locale)
        }
    }

    /// Where attachments wait for the mail app, in the app's own temporary folder.
    private static var shareFolder: URL {
        FileManager.default.temporaryDirectory.appending(path: "Share", directoryHint: .isDirectory)
    }

    /// Removes what earlier launches left in the temporary folder: mail attachments and the
    /// working copies of backups and restores. Called once at launch.
    static func removeTemporaryFiles() {
        let files = FileManager.default
        try? files.removeItem(at: shareFolder)
        let leftovers = (try? files.contentsOfDirectory(at: files.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for url in leftovers where ["Backup-", "Restore-", "Export-"].contains(where: url.lastPathComponent.hasPrefix) {
            try? files.removeItem(at: url)
        }
    }

    // MARK: - Page

    /// The system's default paper (T4); A4 when the system gives none.
    private static var paperSize: CGSize {
        let size = NSPrintInfo.shared.paperSize
        return size.width > 0 && size.height > 0 ? size : CGSize(width: 595, height: 842)
    }

    /// The brand's logo mark, read once from the bundle (D-038).
    private static let logo: LogoMark? = Bundle.main.url(forResource: "logo-mark", withExtension: "svg")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap(LogoMark.init(svg:))

    private static var appName: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
    }
}
