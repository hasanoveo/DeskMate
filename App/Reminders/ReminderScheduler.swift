import AppKit
import Core
import os
@preconcurrency import UserNotifications

/// Keeps the system's pending notifications in line with the reminder plan (T8).
///
/// The plan comes from `ReminderPlanner`; this type turns it into notification requests
/// in the app's language and adds or removes only what differs. It syncs at launch,
/// when tasks, the time, the reminder settings or the language change, and when the app
/// becomes active. Notifications fire at wall-clock times, so the system shows them even
/// when DeskMate is not running.
@MainActor
@Observable
final class ReminderScheduler {
    /// The category of a single-task reminder: it carries the "Mark as Completed" action.
    static let taskCategory = "deskmate.reminder.task"
    static let completeAction = "deskmate.reminder.complete"

    /// Keys of a notification's `userInfo`: the task, or the day of a combined reminder.
    enum UserInfoKey {
        static let taskID = "taskID"
        static let day = "day"
    }

    /// The notification permission, as last read.
    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    @ObservationIgnored private let store: TaskStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    /// Asking happens once per launch at most; the system remembers the answer anyway.
    @ObservationIgnored private var hasAsked = false
    @ObservationIgnored private var categoryLocale: Locale?
    @ObservationIgnored private var activationObserver: (any NSObjectProtocol)?

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "reminders")

    init(store: TaskStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        observe()
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The permission may have changed in System Settings meanwhile.
            MainActor.assumeIsolated { self?.scheduleSync() }
        }
        scheduleSync(after: .zero)
    }

    /// Asks for permission when it was never asked (T11: Settings turns reminders on).
    func requestAuthorizationIfNeeded() {
        Task {
            guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
            hasAsked = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            scheduleSync(after: .zero)
        }
    }

    // MARK: - Syncing

    /// Re-registers whenever something the plan reads changes.
    private func observe() {
        withObservationTracking {
            _ = store.library
            _ = store.now
            _ = store.hasLoaded
            _ = settings.reminderSettings
            _ = settings.language
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.scheduleSync()
                self?.observe()
            }
        }
    }

    /// Syncs after a short pause, so a burst of changes syncs once. Syncs never overlap.
    func scheduleSync(after delay: Duration = .milliseconds(500)) {
        let previous = syncTask
        previous?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await previous?.value
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    private func sync() async {
        guard store.hasLoaded else { return }
        let planner = ReminderPlanner(calendar: store.rules.calendar)
        let planned = planner.reminders(for: store.library.tasks, settings: settings.reminderSettings, now: .now)

        var status = await center.notificationSettings().authorizationStatus
        // Q8, T11: the first deadline asks, whichever way it was set.
        if status == .notDetermined, !planned.isEmpty, !hasAsked {
            hasAsked = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        authorizationStatus = status

        let locale = settings.language.locale
        registerCategory(locale: locale)
        let canNotify = status == .authorized || status == .provisional
        var wanted: [String: UNNotificationRequest] = [:]
        if canNotify {
            for reminder in planned {
                let request = request(for: reminder, locale: locale)
                wanted[request.identifier] = request
            }
        }

        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(ReminderPlanner.identifierPrefix) }
        let stale = pending.filter { wanted[$0] == nil }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        let missing = wanted.values.filter { !pending.contains($0.identifier) }
        for request in missing {
            do {
                try await center.add(request)
            } catch {
                Self.logger.error("Scheduling a reminder failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        Self.logger.info(
            "Reminders synced: \(wanted.count, privacy: .public) wanted, \(stale.count, privacy: .public) removed, \(missing.count, privacy: .public) added, permission \(status.rawValue, privacy: .public)"
        )
    }

    // MARK: - Requests

    /// The notification for a reminder, in the app's language. The deadline is worded as
    /// seen when the notification appears ("today 15:00") (T9). The identifier adds a
    /// digest of the text, so a new language or title replaces the old notification.
    private func request(for reminder: PlannedReminder, locale: Locale) -> UNNotificationRequest {
        let calendar = store.rules.calendar
        let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: calendar.timeZone)
        let fireDate = reminder.fire.date(in: calendar)

        let content = UNMutableNotificationContent()
        switch reminder.content {
        case let .task(id, title, deadline):
            content.title = title
            content.body = Self.localized("Deadline: \(formatting.deadline(deadline, now: fireDate))", locale)
            content.categoryIdentifier = Self.taskCategory
            content.userInfo = [UserInfoKey.taskID: id.uuidString]
        case let .day(day, _, titles):
            content.title = Self.localized("Today: \(titles.count) tasks", locale)
            content.body = titles.formatted(.list(type: .and).locale(locale))
            content.userInfo = [UserInfoKey.day: day.storageString]
        }
        content.sound = .default

        let digest = StableDigest.hex([content.title, content.body, locale.identifier].joined(separator: "\u{1F}"))
        let fire = reminder.fire
        // No time zone: the trigger follows the wall clock (D-018).
        let components = DateComponents(
            year: fire.day.year, month: fire.day.month, day: fire.day.day,
            hour: fire.time.hour, minute: fire.time.minute
        )
        return UNNotificationRequest(
            identifier: reminder.identifier + "." + digest,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }

    /// The "Mark as Completed" action of single-task reminders, titled in the app's language.
    private func registerCategory(locale: Locale) {
        guard categoryLocale != locale else { return }
        categoryLocale = locale
        let complete = UNNotificationAction(
            identifier: Self.completeAction,
            title: Self.localized("Mark as Completed", locale),
            options: []
        )
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.taskCategory, actions: [complete], intentIdentifiers: []),
        ])
    }

    private static func localized(_ resource: LocalizedStringResource, _ locale: Locale) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
