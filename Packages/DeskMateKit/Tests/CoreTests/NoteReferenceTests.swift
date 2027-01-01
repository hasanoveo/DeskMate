import Foundation
import Testing
@testable import Core

/// Links to notes in a text (plan 023, C1 and C4).
@Suite struct NoteReferenceTests {
    static let id = UUID(uuidString: "0A1B2C3D-1111-4222-8333-444455556666")!
    static let link = "[Büdcə](deskmate:note/0A1B2C3D-1111-4222-8333-444455556666)"

    @Test func aTargetNamesTheNoteAndIsReadBack() {
        #expect(NoteReference.target(for: Self.id) == "deskmate:note/0A1B2C3D-1111-4222-8333-444455556666")
        #expect(NoteReference.id(fromTarget: NoteReference.target(for: Self.id)) == Self.id)
        #expect(NoteReference.id(fromTarget: " DeskMate:Note/0a1b2c3d-1111-4222-8333-444455556666 ") == Self.id)
        #expect(NoteReference.id(fromTarget: "deskmate:0A1B2C3D-1111-4222-8333-444455556666") == nil)
        #expect(NoteReference.id(fromTarget: "deskmate:note/not-an-id") == nil)
        #expect(NoteReference.id(fromTarget: "https://example.com/note/0A1B2C3D-1111-4222-8333-444455556666") == nil)
    }

    @Test func aLinkToANoteIsNotAFileOfTheNote() {
        // The attachment code must leave it alone: it is not cleaned up, copied or shown in place.
        #expect(AttachmentReference.id(fromTarget: NoteReference.target(for: Self.id)) == nil)
        #expect(AttachmentReference.ids(in: Self.link).isEmpty)
        #expect(AttachmentReference.files(in: Self.link).isEmpty)
        #expect(AttachmentReference.replacingWithNames(in: Self.link) == Self.link)
        #expect(MarkdownEmbeds.kind(of: Self.link) == nil)
    }

    @Test func theMarkdownKeepsOneLinkWhateverTheTitle() {
        #expect(NoteReference.markdown(text: "Büdcə", id: Self.id) == Self.link)
        #expect(NoteReference.markdown(text: " Plan [v2]\nson ", id: Self.id).hasPrefix("[Plan v2son]("))
        #expect(NoteReference.markdown(text: "  ", id: Self.id, fallback: "Yeni not").hasPrefix("[Yeni not]("))
    }

    @Test func theStylerKnowsTheNoteAndDoesNotOpenIt() {
        let analysis = MarkdownStyler.analysis(of: "Bax: \(Self.link) və https://example.com")
        #expect(analysis.links.count == 2)
        let note = analysis.links[0]
        #expect(note.noteID == Self.id)
        #expect(note.openableURL == nil && note.attachmentID == nil && !note.isImage)
        #expect(analysis.links[1].noteID == nil)
    }

    @Test func aLineThatIsOnlyALinkToANoteIsTextInThePreview() {
        #expect(NoteText.preview(of: "Görüş\n\(Self.link)\nDavamı") == "Büdcə Davamı")
        #expect(NoteText.title(of: Self.link) == "Büdcə")
        // A file of the note alone on its line is still left out.
        #expect(NoteText.preview(of: "Görüş\n![şəkil](deskmate:0A1B2C3D-1111-4222-8333-444455556666)\nDavamı") == "Davamı")
    }

    @Test func targetsAreReplacedAndAMissingNoteLeavesItsText() {
        let other = UUID()
        let text = "A \(Self.link) B [Köhnə](deskmate:note/\(other.uuidString)) C [sayt](https://example.com)"
        let replaced = NoteReference.replacingTargets(in: text) { $0 == Self.id ? "../Notlar/Büdcə.md" : nil }
        #expect(replaced == "A [Büdcə](../Notlar/Büdcə.md) B Köhnə C [sayt](https://example.com)")
        #expect(NoteReference.replacingWithText(in: text) == "A Büdcə B Köhnə C [sayt](https://example.com)")
        #expect(NoteReference.replacingWithText(in: "Adi mətn") == "Adi mətn")
    }

    @Test func theExportLinksToTheNotesFile() throws {
        let now = Date(timeIntervalSince1970: 1_795_687_200)
        let budget = Note(id: Self.id, body: "Büdcə (2027)\nRəqəmlər", createdAt: now)
        let gone = UUID()
        let meeting = Note(body: "Görüş\nBax: \(Self.link) və [silinmiş](deskmate:note/\(gone.uuidString))", createdAt: now.addingTimeInterval(1))
        let task = TaskItem(title: "Hesabat", notes: "Mənbə: \(Self.link)", createdAt: now)
        let export = MarkdownExport(
            library: TaskLibrary(tasks: [task], notes: [budget, meeting]),
            locale: Locale(identifier: "az"),
            timeZone: TimeZone(identifier: "UTC")!
        )
        let note = try #require(export.files.first { $0.path == "Notlar/Görüş.md" }).contents
        #expect(note == "Görüş\nBax: [Büdcə](../Notlar/Büdcə%20%282027%29.md) və silinmiş\n")
        let taskFile = try #require(export.files.first { $0.path == "Tasklar/Hesabat.md" }).contents
        #expect(taskFile.contains("Mənbə: [Büdcə](../Notlar/Büdcə%20%282027%29.md)"))
    }

    @Test func aDocumentForAPDFOrAMailHasOnlyTheLinksText() {
        // The PDF makes a link only of what can be opened; the mail's text has no marks at all.
        let blocks = MarkdownBlocks.blocks(in: "Bax: \(Self.link)")
        #expect(MarkdownBlocks.plainText(in: "Bax: \(Self.link)") == "Bax: Büdcə")
        // An ordinary link still shows where it leads.
        #expect(MarkdownBlocks.plainText(in: "Bax [sayt](https://example.com) burada") == "Bax sayt (https://example.com) burada")
        #expect(!String(describing: blocks).contains("deskmate:note"))
    }
}
