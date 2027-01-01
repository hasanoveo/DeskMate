import AppIntents
import AppKit
import Core
import os

/// The circle of a row in the Tasks widget (V4, V12): asks the app to complete the task. The widget
/// never writes the user's data itself — the request waits in the app group folder until the app
/// carries it out, as one "External Change" undo step. A closed app is started in the background.
struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark as Completed"
    static let isDiscoverable = false

    @Parameter(title: "Task") var taskID: String

    init() {}

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    private static let logger = Logger(subsystem: WidgetEnvironment.appID, category: "widgets")

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID), let groupFolder = WidgetEnvironment.groupFolder else { return .result() }
        do {
            try WidgetCompletionQueue(groupFolder: groupFolder).add(id)
        } catch {
            Self.logger.error("Queuing a completion failed: \(error.localizedDescription, privacy: .public)")
            return .result()
        }
        let name = WidgetShared.changedNotification(group: WidgetEnvironment.group) as CFString
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name), nil, nil, true)
        if NSRunningApplication.runningApplications(withBundleIdentifier: WidgetEnvironment.appID).isEmpty {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.addsToRecentItems = false
            _ = try? await NSWorkspace.shared.openApplication(at: WidgetEnvironment.appURL, configuration: configuration)
        }
        return .result()
    }
}
