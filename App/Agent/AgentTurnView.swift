import Agent
import AI
import Core
import DesignSystem
import SwiftUI

/// One question and its answer in the agent panel: the question on the right on a quiet surface, the
/// answer below at full width without one (DESIGN.md §7).
struct AgentTurnView: View {
    let turn: AgentTurn
    let isLast: Bool
    let onRetry: () -> Void
    let onOpenSettings: () -> Void
    let onOpenMemory: () -> Void
    let onOpen: (ItemRef) -> Void
    let onConfirm: () -> Void
    let onDecline: () -> Void
    @State private var showsWaiting = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            question
            AgentActivityLine(activities: turn.activities, onOpen: onOpen)
            AgentChangeLines(changes: turn.changes, undone: turn.changesUndone, onOpen: onOpen)
            AgentMemoryLines(changes: turn.memoryChanges, undone: turn.changesUndone, onOpenSettings: onOpenMemory)
            if turn.confirmations.contains(where: { $0.decision == .declined }) {
                Text("Not deleted")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
            }
            if let confirmation = turn.pendingConfirmation {
                AgentConfirmationView(confirmation: confirmation, onConfirm: onConfirm, onDecline: onDecline)
            }
            answer
        }
    }

    private var question: some View {
        HStack {
            Spacer(minLength: 0)
            Text(turn.question)
                .font(Typography.body)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.quietFill, in: RoundedRectangle(cornerRadius: Radius.large))
                .frame(maxWidth: Layout.Agent.questionMaxWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("You: \(turn.question)"))
        .accessibilityAddTraits(.isStaticText)
    }

    @ViewBuilder private var answer: some View {
        if !turn.answer.isEmpty {
            AnswerText(markdown: turn.answer)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Agent: \(AnswerText.spoken(turn.answer))"))
                .accessibilityAddTraits(.isStaticText)
        }
        switch turn.status {
        case .working:
            if turn.answer.isEmpty, turn.pendingConfirmation == nil {
                // Nothing for the first moment; then a calm indicator (DESIGN.md §8).
                ProgressView()
                    .controlSize(.small)
                    .opacity(showsWaiting ? 1 : 0)
                    .task {
                        guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
                        showsWaiting = true
                    }
            }
        case .done:
            EmptyView()
        case .stopped:
            Text("Stopped")
                .font(Typography.small)
                .foregroundStyle(Palette.textTertiary)
        case .failed(let error):
            failure(error)
        }
    }

    /// What went wrong, in one sentence, and what can be done (D-077, D-085).
    private func failure(_ error: AIError) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(AIText.message(for: error))
                .font(Typography.body)
                .foregroundStyle(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if isLast {
                HStack(spacing: Spacing.s) {
                    if error != .notConfigured {
                        Button("Try Again", action: onRetry)
                    }
                    if [.notConfigured, .unauthorized, .keyUnavailable].contains(error) {
                        Button("Open Settings", action: onOpenSettings)
                    }
                }
            }
        }
    }
}
