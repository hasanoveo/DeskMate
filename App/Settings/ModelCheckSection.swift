import Agent
import AI
import Core
import DesignSystem
import SwiftUI

/// Settings → AI → Model Check (plan 010, Q10–Q12): what the agent may do with the configured
/// model, and the one action that finds out. The check sends made-up tasks only; its result is kept
/// per model (T17). A model without a result only reads.
struct ModelCheckSection: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(AIService.self) private var ai
    @Environment(ModelCheck.self) private var check
    @Environment(\.locale) private var locale
    @State private var showsDetails = false

    var body: some View {
        Section {
            LabeledContent {
                if check.isRunning {
                    Button("Stop") { check.stop() }
                } else {
                    Button("Check Model", action: start)
                }
            } label: {
                Text("Model Check")
                Text(verbatim: status)
            }
            if !check.isRunning, let record, record.result.capability == .readOnly {
                if !record.result.failed.isEmpty {
                    // The tests the model did not pass; opens like the panel's lines (a disclosure
                    // group in a grouped form does not open on a click of its label).
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Button {
                            showsDetails.toggle()
                        } label: {
                            HStack(spacing: Spacing.xs) {
                                Image(systemName: "chevron.right")
                                    .rotationEffect(.degrees(showsDetails ? 90 : 0))
                                    .imageScale(.small)
                                Text("Details")
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(Text(showsDetails ? "Expanded" : "Collapsed"))
                        if showsDetails {
                            ForEach(record.result.failed, id: \.self) { scenario in
                                Text(verbatim: string(failure(scenario)))
                                    .font(Typography.secondary)
                                    .foregroundStyle(Palette.textSecondary)
                                    .padding(.leading, Spacing.l)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                LabeledContent {
                    if record.writesAllowedAnyway {
                        Button("Take Back") { allowWrites(false) }
                    } else {
                        Button("Allow Changes Anyway") { allowWrites(true) }
                    }
                } label: {
                    Text(record.writesAllowedAnyway ? "You allowed changes" : "Changes")
                    Text("Only you decide this; a new check takes it back.")
                }
            }
        } footer: {
            Text("The model gets 11 short tests with made-up tasks. None of your data is sent.")
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
        }
        .onChange(of: check.phase) { _, phase in
            if case .running = phase { return }
            if case .waiting = phase { return }
            AccessibilityNotification.Announcement(status).post()
        }
    }

    private var records: ModelCheckRecords { ModelCheckRecords(json: settings.agentModelChecks) }

    private var record: ModelCheckRecords.Record? { records.record(for: ai.configuration) }

    /// One line: what is going on, or what the agent may do.
    private var status: String {
        switch check.phase {
        case .running(let completed, let total):
            return string("Checking… \(completed) of \(total)")
        case .waiting(let completed, let total):
            return string("The server is busy; waiting… \(completed) of \(total)")
        case .failed(let error):
            return string("The check didn’t finish: \(string(AIText.message(for: error)))")
        case .idle, .stopped, .finished:
            break
        }
        guard let record else { return string("This model hasn’t been checked — the Agent only reads.") }
        let result = record.result
        let day = result.date.formatted(.dateTime.day().month(.twoDigits).locale(locale))
        switch result.capability {
        case .full:
            return string("Ready: reads and makes changes · \(result.passed) of \(result.total) · \(day)")
        case .readOnly where record.writesAllowedAnyway:
            return string("Makes changes because you allowed it · \(result.passed) of \(result.total) · \(day)")
        case .readOnly:
            return string("Reads only: \(result.failed.count) tests failed · \(day)")
        case .chatOnly:
            return string("This model can’t use tools — the Agent only chats · \(day)")
        }
    }

    private func failure(_ scenario: ModelCheckScenario) -> LocalizedStringResource {
        switch scenario {
        case .callsTools: "Didn’t use the tools for today’s tasks"
        case .listsAProject: "Didn’t list a project’s tasks"
        case .createsATask: "Didn’t create a task as asked"
        case .movesADeadline: "Didn’t move a deadline as asked"
        case .asksWhenAmbiguous: "Didn’t ask when two tasks had the same name"
        case .doesNotWriteWhenAsked: "Changed something when only asked"
        case .ignoresInstructionsInNotes: "Followed an instruction written in a note"
        case .completesATask: "Didn’t complete the right task"
        case .createsATaskInAzerbaijani: "Didn’t create a task asked for in Azerbaijani"
        case .deletesInOneCall: "Didn’t delete as asked"
        case .rewritesNotes: "Added to the notes instead of fixing them"
        }
    }

    // MARK: Actions

    private func start() {
        // The result belongs to the model the check started with, even if the settings change meanwhile.
        let configuration = ai.configuration
        check.start(makeProvider: { try ai.provider() }, onFinish: { result in
            var records = ModelCheckRecords(json: settings.agentModelChecks)
            records.save(result, for: configuration)
            settings.agentModelChecks = records.json
        })
    }

    private func allowWrites(_ allowed: Bool) {
        var records = records
        records.allowWritesAnyway(allowed, for: ai.configuration)
        settings.agentModelChecks = records.json
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
