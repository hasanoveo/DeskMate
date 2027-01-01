import Foundation
import Testing
@testable import Core

/// Everything as Markdown files (plan 006, step 13).
@Suite struct MarkdownExportTests {
    static let utc = TimeZone(identifier: "UTC")!
    static let az = Locale(identifier: "az")
    static let en = Locale(identifier: "en")
    /// 27 November 2026, 10:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_795_773_600)

    struct Sample {
        var library: TaskLibrary
        let report: TaskItem
        let meeting: Note

        init() {
            let now = MarkdownExportTests.now
            let project = Project(name: "Hesabatlar", createdAt: now)
            let quarterly = Tag(name: "rüblük", createdAt: now)
            let meetings = Tag(name: "görüş", createdAt: now)
            report = TaskItem(
                title: "Rüblük hesabatı göndər",
                notes: "\n**Əsas** göstəricilər.\n- cədvəl\n",
                deadline: Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!, time: TimeOfDay(hour: 15)),
                priority: .high,
                projectID: project.id,
                createdAt: now
            )
            let call = TaskItem(
                title: "Zəng: təchizatçı (2/3)?",
                deadline: Deadline(day: LocalDay(year: 2026, month: 11, day: 30)!),
                completedAt: now.addingTimeInterval(-86_400),
                createdAt: now.addingTimeInterval(1)
            )
            let plain = TaskItem(title: "Arxivi təmizlə", createdAt: now.addingTimeInterval(2))
            meeting = Note(body: "# Görüş qeydləri\n\nBüdcə **razılaşdırıldı**.\n\n", createdAt: now)
            let reading = Note(body: "Oxunacaqlar\nMəqalə siyahısı", createdAt: now.addingTimeInterval(60))
            library = TaskLibrary(
                tasks: [report, call, plain],
                projects: [project],
                tags: [quarterly, meetings],
                tagIDsByTask: [report.id: [quarterly.id, meetings.id]],
                subtasksByTask: [report.id: [
                    Subtask(taskID: report.id, title: "Rəqəmləri yığ", completedAt: now, position: 0, createdAt: now),
                    Subtask(taskID: report.id, title: "Layihəni yaz", position: 1, createdAt: now),
                ]],
                notes: [meeting, reading],
                tagIDsByNote: [meeting.id: [meetings.id]],
                noteIDsByTask: [report.id: [meeting.id], call.id: [meeting.id]]
            )
        }

        func export(_ locale: Locale = az) -> MarkdownExport {
            MarkdownExport(library: library, locale: locale, timeZone: utc)
        }
    }

    func contents(_ path: String, in export: MarkdownExport) throws -> String {
        try #require(export.files.first { $0.path == path }).contents
    }

    @Test func foldersAndFileNamesInAzerbaijani() {
        let export = Sample().export()
        #expect(export.folders == ["Tasklar", "Notlar"])
        #expect(export.files.map(\.path) == [
            "Tasklar/Rüblük hesabatı göndər.md",
            "Tasklar/Zəng təchizatçı (2 3).md",
            "Tasklar/Arxivi təmizlə.md",
            "Notlar/Görüş qeydləri.md",
            "Notlar/Oxunacaqlar.md",
        ])
    }

    @Test func foldersInEnglish() {
        let export = Sample().export(Self.en)
        #expect(export.folders == ["Tasks", "Notes"])
        #expect(export.files.first?.path == "Tasks/Rüblük hesabatı göndər.md")
        #expect(export.files.last?.path == "Notes/Oxunacaqlar.md")
    }

    @Test func aTaskFileHasEverythingOfTheTask() throws {
        #expect(try contents("Tasklar/Rüblük hesabatı göndər.md", in: Sample().export()) == """
            # Rüblük hesabatı göndər

            - Deadline: 2026-12-05 15:00
            - Prioritet: Yüksək
            - Layihə: Hesabatlar
            - Teqlər: görüş, rüblük

            **Əsas** göstəricilər.
            - cədvəl

            ## Alt-tasklar

            - [x] Rəqəmləri yığ
            - [ ] Layihəni yaz

            ## Əlaqəli notlar

            - [Görüş qeydləri](../Notlar/Görüş%20qeydləri.md)

            """)
    }

    @Test func completedAndPlainTasks() throws {
        let export = Sample().export()
        // A completed task is exported too, with its completion day.
        #expect(try contents("Tasklar/Zəng təchizatçı (2 3).md", in: export) == """
            # Zəng: təchizatçı (2/3)?

            - Deadline: 2026-11-30
            - Bitib: 2026-11-26

            ## Əlaqəli notlar

            - [Görüş qeydləri](../Notlar/Görüş%20qeydləri.md)

            """)
        #expect(try contents("Tasklar/Arxivi təmizlə.md", in: export) == "# Arxivi təmizlə\n")
    }

    @Test func aNoteFileIsItsTextThenTagsAndTasks() throws {
        let export = Sample().export()
        #expect(try contents("Notlar/Görüş qeydləri.md", in: export) == """
            # Görüş qeydləri

            Büdcə **razılaşdırıldı**.

            ---

            Teqlər: görüş

            Əlaqəli tasklar:

            - [Rüblük hesabatı göndər](../Tasklar/Rüblük%20hesabatı%20göndər.md)
            - [Zəng: təchizatçı (2/3)?](../Tasklar/Zəng%20təchizatçı%20%282%203%29.md)

            """)
        // No tags, no tasks: only the text.
        #expect(try contents("Notlar/Oxunacaqlar.md", in: export) == "Oxunacaqlar\nMəqalə siyahısı\n")
    }

    @Test func aNoteFileLinksToItsNotesBeforeItsTasks() throws {
        var sample = Sample()
        let reading = try #require(sample.library.notes.last)
        sample.library.noteIDsByNote = TaskLibrary.noteLinks([(sample.meeting.id, reading.id)])
        let meeting = try contents("Notlar/Görüş qeydləri.md", in: sample.export())
        #expect(meeting.contains("""
            Teqlər: görüş

            Əlaqəli notlar:

            - [Oxunacaqlar](../Notlar/Oxunacaqlar.md)

            Əlaqəli tasklar:

            """))
        // The link is in the other note's file too: it has no direction.
        #expect(try contents("Notlar/Oxunacaqlar.md", in: sample.export()) == """
            Oxunacaqlar
            Məqalə siyahısı

            ---

            Əlaqəli notlar:

            - [Görüş qeydləri](../Notlar/Görüş%20qeydləri.md)

            """)
        #expect(try contents("Notes/Görüş qeydləri.md", in: sample.export(Self.en)).contains("Linked notes:\n\n- [Oxunacaqlar](../Notes/"))
    }

    @Test func labelsInEnglish() throws {
        let export = Sample().export(Self.en)
        let task = try contents("Tasks/Rüblük hesabatı göndər.md", in: export)
        #expect(task.contains("- Priority: High\n- Project: Hesabatlar\n- Tags: görüş, rüblük"))
        #expect(task.contains("## Subtasks") && task.contains("## Linked notes"))
        #expect(task.contains("(../Notes/Görüş%20qeydləri.md)"))
        let note = try contents("Notes/Görüş qeydləri.md", in: export)
        #expect(note.contains("Tags: görüş\n\nLinked tasks:\n\n- [Rüblük hesabatı göndər](../Tasks/"))
    }

    @Test func everyLinkLeadsToAFileOfTheExport() throws {
        let export = Sample().export()
        let paths = Set(export.files.map(\.path))
        var links = 0
        for file in export.files {
            let folder = file.path.split(separator: "/")[0]
            for match in file.contents.matches(of: /\]\(\.\.\/([^)]+)\)/) {
                let target = try #require(String(match.1).removingPercentEncoding)
                #expect(paths.contains(target), "\(file.path) → \(target)")
                #expect(!target.hasPrefix(folder + "/"))
                links += 1
            }
        }
        #expect(links == 4)
    }

    @Test func sameAndEmptyTitlesGetNamesOfTheirOwn() {
        let now = Self.now
        let tasks = ["Plan", "plan", "Plan", " /:? ", "//"].enumerated().map { index, title in
            TaskItem(title: title, createdAt: now.addingTimeInterval(Double(index)))
        }
        let blank = Note(body: " \n", createdAt: now)
        let marks = Note(body: "#\n---", createdAt: now.addingTimeInterval(1))
        let linked = TaskLibrary(tasks: tasks, notes: [blank, marks], noteIDsByTask: [tasks[0].id: [blank.id]])
        let export = MarkdownExport(library: linked, locale: Self.az, timeZone: Self.utc)
        #expect(export.files.map(\.path) == [
            "Tasklar/Plan.md", "Tasklar/plan 2.md", "Tasklar/Plan 3.md", "Tasklar/Task.md", "Tasklar/Task 2.md",
            "Notlar/Not.md", "Notlar/Not 2.md",
        ])
        // A note without text is linked by its file name.
        #expect(export.files[0].contents.contains("- [Not](../Notlar/Not.md)"))
        #expect(export.files[5].contents == "---\n\nƏlaqəli tasklar:\n\n- [Plan](../Tasklar/Plan.md)\n")
    }

    @Test func linkTextAndPathAreEscaped() {
        #expect(MarkdownExport.link("a [b] c", to: "../N/x (1) #2 50%.md") == #"- [a \[b\] c](../N/x%20%281%29%20%232%2050%25.md)"#)
    }

    @Test func anEmptyLibraryGivesTwoEmptyFolders() {
        let export = MarkdownExport(library: .empty, locale: Self.en, timeZone: Self.utc)
        #expect(export.folders == ["Tasks", "Notes"])
        #expect(export.files.isEmpty)
    }

    @Test func writingPutsTheSameFilesOnDisk() throws {
        let export = Sample().export()
        let scratch = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-export-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let folder = scratch.appending(path: "DeskMate ixrac 2026-11-27", directoryHint: .isDirectory)

        try export.write(to: folder)

        let found = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]))
            .compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .map { url in url.pathComponents.suffix(2).joined(separator: "/").precomposedStringWithCanonicalMapping }
        #expect(Set(found) == Set(export.files.map(\.path)))
        #expect(found.count == 5)
        for file in export.files {
            #expect(try String(contentsOf: folder.appending(path: file.path), encoding: .utf8) == file.contents)
        }
        // Writing into a folder that exists is refused: nothing is merged or overwritten.
        #expect(throws: (any Error).self) { try export.write(to: folder) }
    }

    @Test func writingAnEmptyExportMakesTheFolders() throws {
        let scratch = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-export-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let folder = scratch.appending(path: "Export", directoryHint: .isDirectory)
        try MarkdownExport(library: .empty, locale: Self.en, timeZone: Self.utc).write(to: folder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["Notes", "Tasks"])
    }

    // MARK: - Delivery and names

    @Test func deliveryPlacesAFolderAndReplacesAnOlderOne() throws {
        let scratch = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-export-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let chosen = scratch.appending(path: "Chosen", directoryHint: .isDirectory)

        let first = scratch.appending(path: "work-1", directoryHint: .isDirectory)
        try Sample().export().write(to: first)
        try FileDelivery.place(first, at: chosen)
        #expect(try FileManager.default.contentsOfDirectory(atPath: chosen.path).sorted() == ["Notlar", "Tasklar"])

        let second = scratch.appending(path: "work-2", directoryHint: .isDirectory)
        try MarkdownExport(library: .empty, locale: Self.en, timeZone: Self.utc).write(to: second)
        try FileDelivery.place(second, at: chosen)
        #expect(try FileManager.default.contentsOfDirectory(atPath: chosen.path).sorted() == ["Notes", "Tasks"])

        // A place that cannot be written: an error and nothing left there.
        let nowhere = scratch.appending(path: "missing/Chosen", directoryHint: .isDirectory)
        #expect(throws: (any Error).self) { try FileDelivery.place(chosen, at: nowhere) }
        #expect(!FileManager.default.fileExists(atPath: nowhere.path))
    }

    @Test func suggestedNames() {
        #expect(ExportNames.backup(on: Self.now, locale: Self.az, timeZone: Self.utc) == "DeskMate ehtiyat nüsxəsi 2026-11-27")
        #expect(ExportNames.backup(on: Self.now, locale: Self.en, timeZone: Self.utc) == "DeskMate Backup 2026-11-27")
        #expect(ExportNames.exportFolder(on: Self.now, locale: Self.az, timeZone: Self.utc) == "DeskMate ixrac 2026-11-27")
        #expect(ExportNames.exportFolder(on: Self.now, locale: Self.en, timeZone: Self.utc) == "DeskMate Export 2026-11-27")
        #expect(ExportNames.untitledTask(locale: Self.az) == "Task")
        // The day is the user's day, not the UTC one.
        let baku = TimeZone(identifier: "Asia/Baku")!
        let lateEvening = Date(timeIntervalSince1970: 1_795_773_600 + 11 * 3600) // 21:00 UTC, 01:00 in Baku
        #expect(ExportNames.backup(on: lateEvening, locale: Self.en, timeZone: baku) == "DeskMate Backup 2026-11-28")
    }

    // MARK: - A note's project (plan 012, T7)

    @Test func aNoteFileNamesItsProject() throws {
        let sample = Sample()
        var library = sample.library
        let project = try #require(library.projects.first)
        var meeting = sample.meeting
        meeting.projectID = project.id
        library.notes = library.notes.map { $0.id == meeting.id ? meeting : $0 }
        var reading = try #require(library.notes.first { $0.id != meeting.id })
        reading.projectID = project.id
        library.notes = library.notes.map { $0.id == reading.id ? reading : $0 }

        let az = MarkdownExport(library: library, locale: Self.az, timeZone: Self.utc)
        #expect(try contents("Notlar/Görüş qeydləri.md", in: az).contains("---\n\nLayihə: Hesabatlar\n\nTeqlər: görüş\n\nƏlaqəli tasklar:"))
        // A note with only a project gets the line too.
        #expect(try contents("Notlar/Oxunacaqlar.md", in: az) == "Oxunacaqlar\nMəqalə siyahısı\n\n---\n\nLayihə: Hesabatlar\n")

        let en = MarkdownExport(library: library, locale: Self.en, timeZone: Self.utc)
        #expect(try contents("Notes/Görüş qeydləri.md", in: en).contains("---\n\nProject: Hesabatlar\n\nTags: görüş"))
    }

    @Test func aNoteWithoutAProjectHasNoProjectLine() throws {
        let export = Sample().export()
        #expect(try !contents("Notlar/Görüş qeydləri.md", in: export).contains("Layihə:"))
    }
}

/// Files added to notes and tasks in the export (plan 016, step 6).
@Suite struct MarkdownExportAttachmentTests {
    @Test func referencedFilesAreCopiedAndLinked() throws {
        let image = Attachment(name: "Ekran şəkli.png", typeIdentifier: "public.png", byteCount: 3, createdAt: Date(timeIntervalSince1970: 1))
        let twin = Attachment(name: "Ekran şəkli.png", typeIdentifier: "public.png", byteCount: 3, createdAt: Date(timeIntervalSince1970: 2))
        let unused = Attachment(name: "Köhnə.pdf", typeIdentifier: "com.adobe.pdf", byteCount: 3, createdAt: .now)
        let note = Note(body: "Plan\n![Ekran şəkli.png](deskmate:\(image.id.uuidString))", createdAt: .now)
        let task = TaskItem(title: "Task", notes: "[Ekran şəkli.png](deskmate:\(twin.id.uuidString))", createdAt: .now)
        let library = TaskLibrary(tasks: [task], notes: [note])
        let export = MarkdownExport(library: library, locale: Locale(identifier: "az"), attachments: [unused, twin, image])
        #expect(export.folders == ["Tasklar", "Notlar", "Fayllar"])
        #expect(Set(export.attachmentFiles.map(\.path)) == ["Fayllar/Ekran şəkli.png", "Fayllar/Ekran şəkli 2.png"])
        let noteFile = try #require(export.files.first { $0.path.hasPrefix("Notlar/") })
        #expect(noteFile.contents.contains("![Ekran şəkli.png](../Fayllar/Ekran%20şəkli.png)"))
        let taskFile = try #require(export.files.first { $0.path.hasPrefix("Tasklar/") })
        #expect(taskFile.contents.contains("[Ekran şəkli.png](../Fayllar/Ekran%20şəkli%202.png)"))
    }

    @Test func withoutFilesThereIsNoFilesFolder() {
        let export = MarkdownExport(library: TaskLibrary(notes: [Note(body: "Sadə", createdAt: .now)]), locale: Locale(identifier: "en"))
        #expect(export.folders == ["Tasks", "Notes"])
        #expect(export.attachmentFiles.isEmpty)
    }
}

/// People in the Markdown export (plan 029, P16): a line in the files of their tasks and notes,
/// and one file with everyone and their mail addresses.
@Suite struct MarkdownExportPeopleTests {
    let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: MarkdownExportTests.now)
    let kamran = Person(name: "Kamran Quliyev", createdAt: MarkdownExportTests.now)

    func sample() -> MarkdownExportTests.Sample {
        var sample = MarkdownExportTests.Sample()
        sample.library.people = [leyla, kamran]
        sample.library.personIDsByTask = [sample.report.id: [leyla.id, kamran.id]]
        sample.library.personIDsByNote = [sample.meeting.id: [leyla.id]]
        return sample
    }

    func contents(_ path: String, in export: MarkdownExport) throws -> String {
        try #require(export.files.first { $0.path == path }).contents
    }

    @Test func aTaskFileNamesItsPeopleAfterTheTags() throws {
        let file = try contents("Tasklar/Rüblük hesabatı göndər.md", in: sample().export())
        #expect(file.contains("- Teqlər: görüş, rüblük\n- Şəxslər: Kamran Quliyev, Leyla Əliyeva\n"))
        #expect(!file.contains("@"))
    }

    @Test func aNoteFileNamesItsPeopleAfterTheTags() throws {
        let file = try contents("Notlar/Görüş qeydləri.md", in: sample().export())
        #expect(file.contains("Teqlər: görüş\n\nŞəxslər: Leyla Əliyeva\n\nƏlaqəli tasklar:"))
    }

    @Test func everyoneIsInOneFileWithTheirAddresses() throws {
        #expect(try contents("Şəxslər.md", in: sample().export()) == """
            # Şəxslər

            - Kamran Quliyev
            - Leyla Əliyeva — leyla@example.com

            """)
        #expect(sample().export(MarkdownExportTests.en).files.contains { $0.path == "People.md" })
        // Nobody: no file.
        #expect(!MarkdownExportTests.Sample().export().files.contains { !$0.path.contains("/") })
    }

    @Test func aNoteWithOnlyPeopleGetsTheLine() throws {
        var sample = sample()
        let reading = try #require(sample.library.notes.first { $0.title == "Oxunacaqlar" })
        sample.library.personIDsByNote[reading.id] = [kamran.id]
        #expect(try contents("Notlar/Oxunacaqlar.md", in: sample.export()) == "Oxunacaqlar\nMəqalə siyahısı\n\n---\n\nŞəxslər: Kamran Quliyev\n")
    }
}
