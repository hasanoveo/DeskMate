import AppKit
import Core
import MCP

/// Answers the MCP helper (`deskmate-mcp`, plan 025, D-188): each Apple Event carries one MCP
/// message as text, and its reply carries the answer — empty for a notification.
@MainActor
final class MCPResponder: NSObject {
    static let shared = MCPResponder()

    /// The helper's event: 'DMcp' / 'Call'. The helper uses the same codes.
    static let eventClass: AEEventClass = 0x444D_6370
    static let eventID: AEEventID = 0x4361_6C6C

    /// What the client's model is told about DeskMate as a whole.
    static let instructions = """
        DeskMate is the user's own task and note app on this Mac. Use its tools when the user asks to put something \
        into DeskMate (a task, a note, a tag, a project, a link) or, when reading is allowed, to look something up \
        there. Give deadlines in the user's own words. A project must already exist: see list_projects_and_tags. \
        Every call can be undone by the user in DeskMate (Edit > Undo).
        """

    private var server: MCPServer?

    func configure(server: MCPServer) {
        self.server = server
    }

    /// Starts listening; called before launching finishes, so the event that launched the app is
    /// not lost.
    func install() {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handle(_:reply:)), forEventClass: Self.eventClass, andEventID: Self.eventID
        )
    }

    @objc private func handle(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        let line = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue ?? ""
        let manager = NSAppleEventManager.shared()
        guard let server, let suspension = manager.suspendCurrentAppleEvent() else { return }
        Task { @MainActor in
            let answer = await server.handle(line) ?? ""
            manager.replyAppleEvent(forSuspensionID: suspension)
                .setParam(NSAppleEventDescriptor(string: answer), forKeyword: keyDirectObject)
            manager.resume(withSuspensionID: suspension)
        }
    }
}
