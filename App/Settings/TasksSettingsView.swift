import AppKit
import Core
import DesignSystem
import SwiftUI
@preconcurrency import UserNotifications

/// Settings → Tasks (Plan 004, Q10): deadline reminders. Each setting is a control with
/// one line of explanation; turning reminders off hides the other two.
struct TasksSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.reminderScheduler) private var reminders

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                Toggle(isOn: $settings.remindersEnabled) {
                    Text("Reminders")
                    Text("A notification is shown when a deadline comes.")
                }

                if settings.remindersEnabled {
                    Picker(selection: $settings.reminderLead) {
                        ForEach(ReminderLead.allCases) { lead in
                            Text(lead.title).tag(lead)
                        }
                    } label: {
                        Text("Deadlines with a time")
                        Text("How long before the deadline the reminder comes.")
                    }

                    DatePicker(selection: untimedTime, displayedComponents: .hourAndMinute) {
                        Text("Deadlines without a time")
                        Text("The day’s deadlines are reminded of at this time, in one notification.")
                    }
                }
            }

            if reminders?.authorizationStatus == .denied {
                Section {
                    // Text and button side by side, each read on its own by VoiceOver.
                    HStack(spacing: Spacing.m) {
                        Text("Notifications are turned off for DeskMate in macOS.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Open System Settings", action: openNotificationSettings)
                    }
                }
            }

            // What leaves the app with a task (plan 006, Q1): its own text always does; the
            // notes linked to it are another matter.
            Section("PDF and mail") {
                Picker(selection: $settings.pdfLinkedNotes) {
                    ForEach(LinkedNotesInExport.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                } label: {
                    Text("Linked notes")
                    Text("What a task’s PDF and mail show of its linked notes.")
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: settings.remindersEnabled) { _, isEnabled in
            // Q8: turning reminders on asks for permission when it was never asked.
            if isEnabled { reminders?.requestAuthorizationIfNeeded() }
        }
    }

    /// The untimed reminder time as a date today, for the system time picker.
    private var untimedTime: Binding<Date> {
        Binding(
            get: {
                let time = settings.untimedReminderTime
                return Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                if let time = TimeOfDay(hour: parts.hour ?? 9, minute: parts.minute ?? 0) {
                    settings.untimedReminderTime = time
                }
            }
        )
    }

    /// macOS notification settings for this app; the bundle id comes from the app itself.
    private func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }
}

extension ReminderLead {
    var title: LocalizedStringKey {
        switch self {
        case .atTime: "At the deadline"
        case .minutes5: "5 minutes before"
        case .minutes15: "15 minutes before"
        case .minutes30: "30 minutes before"
        case .hour1: "1 hour before"
        }
    }
}

extension LinkedNotesInExport {
    var title: LocalizedStringKey {
        switch self {
        case .none: "Not shown"
        case .titles: "Titles only"
        case .full: "Full text"
        }
    }
}

extension EnvironmentValues {
    /// Deadline reminders; `nil` when the database could not be opened.
    @Entry var reminderScheduler: ReminderScheduler? = nil
}
