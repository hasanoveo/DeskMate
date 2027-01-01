import Core
import DesignSystem
import SwiftUI

/// Settings → Agent → Instructions (plan 021, Q4): the user's own words to the agent — how to write
/// tasks and notes, how to answer. Sent with every question after the built-in rules, which they
/// cannot set aside. Saved as typed; "Reset to Default" empties the field and goes back with ⌘Z.
struct AgentInstructionsSection: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.undoManager) private var undoManager
    @Environment(\.locale) private var locale

    /// The count shows only near the limit.
    private static let countShownFrom = SettingsStore.agentInstructionsLimit * 9 / 10

    var body: some View {
        @Bindable var settings = settings
        Section {
            TextEditor(text: $settings.agentInstructions)
                .font(Typography.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: Layout.Settings.instructionsMinHeight, maxHeight: Layout.Settings.instructionsMaxHeight)
                .fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .topLeading) {
                    if settings.agentInstructions.isEmpty {
                        Text("For example: Start task titles with a verb. In a task's notes, give the goal first, then a list. Use headings in long notes.")
                            .font(Typography.body)
                            .foregroundStyle(Palette.textTertiary)
                            .padding(.leading, Spacing.xs)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(Text("Instructions to the Agent"))
        } header: {
            Text("Instructions")
        } footer: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text("The agent follows these with every question, after its own rules.")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if settings.agentInstructions.count >= Self.countShownFrom {
                    Text(verbatim: count)
                        .font(Typography.small)
                        .foregroundStyle(Palette.textSecondary)
                        .monospacedDigit()
                }
                if !settings.agentInstructions.isEmpty {
                    Button("Reset to Default", action: reset)
                        .controlSize(.small)
                }
            }
        }
    }

    /// "1 850 / 2 000", in the app's language.
    private var count: String {
        let format = IntegerFormatStyle<Int>.number.locale(locale)
        return "\(settings.agentInstructions.count.formatted(format)) / \(SettingsStore.agentInstructionsLimit.formatted(format))"
    }

    /// Empties the field; ⌘Z brings the text back.
    private func reset() {
        let old = settings.agentInstructions
        settings.agentInstructions = ""
        undoManager?.registerUndo(withTarget: settings) { $0.agentInstructions = old }
    }
}
