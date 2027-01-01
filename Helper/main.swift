import AppKit
import Foundation

// deskmate-mcp (plan 025, D-188): the MCP server an MCP client such as Claude starts on this Mac.
// It reads one JSON-RPC message per line from stdin, hands each request to the DeskMate app it
// lives in by Apple Event, and writes the app's answer to stdout. It keeps no data and writes
// nothing: the app does the work. Logs go to stderr; stdout carries only MCP messages.

/// The app's event: 'DMcp' / 'Call' (the app's `MCPResponder` uses the same codes).
let eventClass: AEEventClass = 0x444D_6370
let eventID: AEEventID = 0x4361_6C6C
/// Longest wait for one answer; a tool call is quick, the app's launch takes a few seconds.
let answerTimeout: TimeInterval = 60

setvbuf(stdout, nil, _IOLBF, 0)

func log(_ text: String) {
    FileHandle.standardError.write(Data(("deskmate-mcp: " + text + "\n").utf8))
}

/// The app this helper is part of: `DeskMate.app/Contents/Helpers/deskmate-mcp`.
let appURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let bundleID = Bundle(url: appURL)?.bundleIdentifier

/// A JSON-RPC error answer for request `id`.
func errorLine(id: Any, _ message: String) -> String {
    let object: [String: Any] = ["jsonrpc": "2.0", "id": id, "error": ["code": -32603, "message": message]]
    let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    return String(decoding: data, as: UTF8.self)
}

/// Opens the app in the background when it is not running; its window does not come forward.
func launchAppIfNeeded(_ bundleID: String) {
    guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { return }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = false
    configuration.addsToRecentItems = false
    let done = DispatchSemaphore(value: 0)
    NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
        if let error { log("could not open the app: \(error.localizedDescription)") }
        done.signal()
    }
    done.wait()
}

enum SendFailure: Error {
    case notPermitted
    case unreachable(Int)
}

/// Sends `line` to the app and returns its answer; retries while a just-opened app is not ready.
func send(_ line: String, to bundleID: String) throws(SendFailure) -> String {
    launchAppIfNeeded(bundleID)
    let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
    var lastCode = 0
    for _ in 0..<50 {
        let event = NSAppleEventDescriptor(
            eventClass: eventClass, eventID: eventID, targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(NSAppleEventDescriptor(string: line), forKeyword: keyDirectObject)
        do {
            let reply = try event.sendEvent(options: [.waitForReply], timeout: answerTimeout)
            if let code = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, code != 0 {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
            }
            return reply.paramDescriptor(forKeyword: keyDirectObject)?.stringValue ?? ""
        } catch {
            lastCode = (error as NSError).code
            switch lastCode {
            case -1743: throw .notPermitted
            // Not running yet, or running but not handling events yet.
            case -600, -609, -1708, -1712: usleep(200_000)
            default: throw .unreachable(lastCode)
            }
        }
    }
    throw .unreachable(lastCode)
}

while let line = readLine(strippingNewline: true) {
    let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
    // A notification or a client's response needs no answer and no app.
    guard let message, let id = message["id"], message["method"] != nil else {
        if message == nil, !line.trimmingCharacters(in: .whitespaces).isEmpty {
            print(#"{"error":{"code":-32700,"message":"The message is not JSON."},"id":null,"jsonrpc":"2.0"}"#)
        }
        continue
    }
    guard let bundleID else {
        print(errorLine(id: id, "deskmate-mcp must be run from inside the DeskMate app."))
        continue
    }
    do {
        let answer = try send(line, to: bundleID)
        if !answer.isEmpty { print(answer) }
    } catch .notPermitted {
        log("macOS did not allow sending events to DeskMate")
        print(errorLine(
            id: id,
            "macOS does not allow this to reach DeskMate. The user can allow it in System Settings > Privacy & Security "
                + "> Automation, then try again."
        ))
    } catch .unreachable(let code) {
        log("DeskMate did not answer (\(code))")
        print(errorLine(id: id, "DeskMate did not answer. Open DeskMate and try again."))
    }
}
