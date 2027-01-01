import AppKit
import Foundation

/// How Claude on this Mac is connected to DeskMate (plan 025, D-189): a Claude Desktop extension
/// that starts the helper inside this app, or a command for Claude Code. Paths come from where
/// this app is now; nothing is fixed in the code (Q8).
enum ClaudeConnection {
    /// The server's name in Claude: its tools are `deskmate`'s.
    static let serverName = "deskmate"

    /// The MCP helper inside this app.
    static var helperURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers/deskmate-mcp")
    }

    /// The Claude Code command that adds DeskMate for all of the user's projects.
    static var claudeCodeCommand: String {
        "claude mcp add --scope user --transport stdio \(serverName) -- \(shellQuoted(helperURL.path))"
    }

    enum Failure: Error {
        /// The extension file could not be written.
        case notCreated
        /// No app on this Mac opens a Claude Desktop extension.
        case noClaudeDesktop
    }

    /// Writes the Claude Desktop extension and opens it in Claude Desktop, which asks the user to
    /// install it.
    @MainActor
    static func addToClaudeDesktop() async throws(Failure) {
        let file = try makeExtension()
        guard let claude = NSWorkspace.shared.urlForApplication(toOpen: file) else { throw .noClaudeDesktop }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do {
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: claude, configuration: configuration)
        } catch {
            throw .noClaudeDesktop
        }
    }

    /// A `.mcpb` file (a zip with `manifest.json`) whose server is the helper inside this app.
    static func makeExtension() throws(Failure) -> URL {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appending(path: "ClaudeExtension-\(UUID().uuidString)")
        let content = folder.appending(path: "content")
        let file = folder.appending(path: "DeskMate.mcpb")
        do {
            try fileManager.createDirectory(at: content, withIntermediateDirectories: true)
            try manifest().write(to: content.appending(path: "manifest.json"))
            let zip = Process()
            zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            // Without --keepParent the archive's root is the folder's content: manifest.json. Without
            // extended attributes: the sandbox marks the file, and an archive would carry "._manifest.json".
            zip.arguments = ["-c", "-k", "--norsrc", "--noextattr", "--noqtn", "--noacl", content.path, file.path]
            try zip.run()
            zip.waitUntilExit()
            guard zip.terminationStatus == 0 else { throw Failure.notCreated }
        } catch {
            throw .notCreated
        }
        return file
    }

    /// The extension's manifest (MCPB manifest 0.3, a binary server).
    static func manifest() throws -> Data {
        let helper = helperURL.path
        let object: [String: Any] = [
            "manifest_version": "0.3",
            "name": serverName,
            "display_name": "DeskMate",
            "version": semanticVersion(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String),
            "description": "Tasks and notes in DeskMate on this Mac.",
            "author": ["name": "DeskMate"],
            "server": [
                "type": "binary",
                "entry_point": helper,
                "mcp_config": ["command": helper, "args": [String]()],
            ],
        ]
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// "0.1" as "0.1.0": an extension's version has three parts.
    static func semanticVersion(_ version: String?) -> String {
        var parts = (version ?? "").split(separator: ".").map(String.init).filter { Int($0) != nil }
        if parts.isEmpty { parts = ["0"] }
        while parts.count < 3 { parts.append("0") }
        return parts.prefix(3).joined(separator: ".")
    }

    /// `text` as one shell word.
    static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
