import Foundation
import Testing
@testable import Core

@Suite struct WidgetLinkTests {
    static let id = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!

    @Test(arguments: [
        WidgetLink.task(id), .note(id),
        .list(.today), .list(.upcoming), .list(.project(id)), .list(.tag(id)),
        .newTask(.today), .newTask(.upcoming), .newTask(.project(id)), .newTask(.tag(id)),
        .notes(.all), .notes(.project(id)), .notes(.tag(id)),
        .newNote(.all), .newNote(.project(id)), .newNote(.tag(id)),
    ])
    func readsWhatItWrites(link: WidgetLink) {
        #expect(WidgetLink(url: link.url(scheme: "deskmate")) == link)
        #expect(WidgetLink(url: link.url(scheme: "deskmate-probe")) == link)
    }

    @Test func addresses() {
        #expect(WidgetLink.task(Self.id).url(scheme: "deskmate").absoluteString
            == "deskmate://task/6F9619FF-8B86-D011-B42D-00C04FC964FF")
        #expect(WidgetLink.newTask(.today).url(scheme: "deskmate").absoluteString == "deskmate://new-task/today")
        #expect(WidgetLink.notes(.all).url(scheme: "deskmate").absoluteString == "deskmate://notes/all")
        #expect(WidgetLink.newNote(.tag(Self.id)).url(scheme: "deskmate").absoluteString
            == "deskmate://new-note/tag/6F9619FF-8B86-D011-B42D-00C04FC964FF")
        #expect(WidgetLink(url: URL(string: "deskmate://task/6f9619ff-8b86-d011-b42d-00c04fc964ff")!) == .task(Self.id))
    }

    @Test(arguments: [
        "deskmate://", "deskmate://task", "deskmate://task/not-an-id", "deskmate://note/\(id.uuidString)/more",
        "deskmate://list/completed", "deskmate://notes/today", "deskmate://new-note", "deskmate://notes/project", "deskmate://list/project", "deskmate://list/tag/x", "deskmate://delete/today",
        // The Markdown links of notes' files are not widget links.
        "deskmate:\(id.uuidString)", "deskmate:note/\(id.uuidString)",
    ])
    func unknownAddressesAreNotLinks(address: String) {
        #expect(WidgetLink(url: URL(string: address)!) == nil)
    }

    @Test func listsAreSidebarItems() {
        #expect(WidgetTaskSource.today.sidebarItem == .section(.today))
        #expect(WidgetTaskSource.project(Self.id).sidebarItem == .project(Self.id))
        #expect(WidgetNoteSource.all.sidebarItem == .section(.notes))
        #expect(WidgetNoteSource.tag(Self.id).sidebarItem == .tag(Self.id))
        #expect(WidgetNoteSource.project(Self.id).newNoteProjectID == Self.id)
        #expect(WidgetNoteSource.tag(Self.id).newNoteProjectID == nil)
    }

    @Test func settingIdentifiers() {
        for source in [WidgetTaskSource.today, .upcoming, .project(Self.id), .tag(Self.id)] {
            #expect(WidgetTaskSource(identifier: source.identifier) == source)
        }
        #expect(WidgetTaskSource.tag(Self.id).identifier == "tag/6F9619FF-8B86-D011-B42D-00C04FC964FF")
        #expect(WidgetTaskSource(identifier: "completed") == nil)
        for source in [WidgetNoteSource.all, .project(Self.id), .tag(Self.id)] {
            #expect(WidgetNoteSource(identifier: source.identifier) == source)
        }
        #expect(WidgetNoteSource(identifier: "today") == nil)
    }
}
