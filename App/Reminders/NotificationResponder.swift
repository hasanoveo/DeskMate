import AppKit
import Core
import os
@preconcurrency import UserNotifications

/// Answers reminder notifications (T10): shows them while DeskMate is in front, opens the
/// task (or Today, for a combined reminder) on a click, and completes the task from the
/// "Mark as Completed" button — also when DeskMate was not running and the system started it.
@MainActor
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationResponder()

    private var store: TaskStore?
    private var navigator: AppNavigator?

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "reminders")

    /// Called from the app's initializer, before launching finishes.
    func configure(store: TaskStore?, navigator: AppNavigator) {
        self.store = store
        self.navigator = navigator
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let taskID = (info[ReminderScheduler.UserInfoKey.taskID] as? String).flatMap(UUID.init(uuidString:))
        let isDay = info[ReminderScheduler.UserInfoKey.day] is String
        let action = response.actionIdentifier
        await handle(action: action, taskID: taskID, isDay: isDay)
    }

    private func handle(action: String, taskID: UUID?, isDay: Bool) {
        switch action {
        case ReminderScheduler.completeAction:
            guard let taskID, let store else { return }
            do {
                // No undo step: the notification is outside the window's undo history (D-021).
                try store.editor.setCompleted(true, id: taskID, undoManager: nil)
            } catch {
                Self.logger.error("Completing from a notification failed: \(error.localizedDescription, privacy: .public)")
            }
        case UNNotificationDefaultActionIdentifier:
            guard let navigator else { return }
            if let taskID {
                navigator.go(to: .task(taskID))
            } else if isDay {
                navigator.go(to: .item(.section(.today)))
            }
            NSApp.activate()
            navigator.openMainWindow?()
        default:
            break
        }
    }
}

/// Sets the notification delegate before launching finishes, so a click or button that
/// started the app is not lost (T10). Once the menu bar exists, hides its empty Help menu.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor private let helpMenu = HelpMenuRemover()

    func applicationWillFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            UNUserNotificationCenter.current().delegate = NotificationResponder.shared
            MCPResponder.shared.install()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            helpMenu.start()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            LinkResponder.shared.open(urls)
        }
    }
}
