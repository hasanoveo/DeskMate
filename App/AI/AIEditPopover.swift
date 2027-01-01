import AI
import Core
import DesignSystem
import SwiftUI

/// What "Edit with AI" was opened on.
struct AIEditContext {
    enum Scope {
        case selection
        case wholeText
        case allNotes

        var name: LocalizedStringResource {
            switch self {
            case .selection: "Selected text"
            case .wholeText: "Whole text"
            case .allNotes: "All notes"
            }
        }
    }

    /// The text the rewriting actions work on: the selection, or the whole field.
    let text: String
    let scope: Scope
    /// What a title is suggested from; `nil` when there is nothing to suggest one from.
    var titleSource: String?
    /// What the title's source is called: a task's notes, or a note's whole text.
    var titleScope: Scope = .wholeText
    /// An accepted title is added to the text (a note) instead of replacing a title (a task).
    var titleIsInserted = false
    /// Runs this at once instead of showing the list (⌘K "Suggest Title").
    var initialAction: TextEditAction?

    /// The longest text the rewriting actions send, in UTF-16 units (plan 019): a book is not sent
    /// whole — a part of it is selected first.
    static let textLimit = 24_000
    /// How much of the start of its source a title is suggested from, in characters.
    static let titleSourceLimit = 8_000

    /// The text is longer than the rewriting actions send.
    var isTooLong: Bool { text.utf16.count > Self.textLimit }

    /// What a title is suggested from: the start of its source.
    var titleText: String { String((titleSource ?? text).prefix(Self.titleSourceLimit)) }
}

/// The "Edit with AI" popover (DESIGN.md §7). First a field over a short list of actions, like the
/// project and tag pickers: typing filters the list and offers what was typed as a free instruction.
/// Then the proposal, written as it arrives next to the untouched original: Return accepts it,
/// ⌘R asks again, Escape leaves everything as it was.
struct AIEditPopover: View {
    let context: AIEditContext
    let ai: AIService
    let run: TextEditRun
    /// Applies an accepted proposal; `false` when the text it was made for is no longer there.
    let onAccept: (TextEditAction, String) -> Bool
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.locale) private var locale
    @State private var query = ""
    @State private var highlighted = 0
    /// The wait has lasted long enough to be shown (DESIGN.md §8).
    @State private var showsWaiting = false
    /// The proposal could not be applied: the text changed under it.
    @State private var isStale = false
    @FocusState private var fieldIsFocused: Bool
    /// The keyboard is on the popover itself: once the field is gone, Return and ⌘R still arrive.
    @FocusState private var contentIsFocused: Bool

    private var actions: [TextEditAction] {
        TextEditAction.rewriting + (context.titleSource == nil ? [] : [.suggestTitle])
    }

    /// The actions the typed text matches and, last, the typed text as an instruction of its own.
    private var rows: [TextEditAction] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return actions }
        let folded = TextFolding.fold(typed)
        return actions.filter { TextFolding.fold(string(Self.title(of: $0))).contains(folded) } + [.custom(typed)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if !ai.configuration.isReady {
                message(AIText.message(for: .notConfigured), offersSettings: true, offersRetry: false)
            } else {
                switch run.phase {
                case .choosing where context.isTooLong && context.initialAction != .suggestTitle:
                    // Nothing is sent: a part is to be selected (plan 019).
                    Text("The text is too long. Select a part of it.")
                        .font(Typography.body)
                        .foregroundStyle(Palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                case .choosing:
                    chooser
                case let .running(action, text):
                    proposal(action: action, text: text, isReady: false)
                case let .ready(action, proposal):
                    self.proposal(action: action, text: proposal, isReady: true)
                case let .failed(action, error):
                    header(action)
                    message(
                        AIText.message(for: error),
                        offersSettings: [.notConfigured, .unauthorized, .keyUnavailable].contains(error),
                        offersRetry: error != .notConfigured
                    )
                }
            }
        }
        .padding(Spacing.m)
        .frame(width: Layout.AIEdit.width)
        .focusable(!isChoosing)
        .focusEffectDisabled()
        .focused($contentIsFocused)
        .onKeyPress(.return) {
            guard case let .ready(action, proposal) = run.phase else { return .ignored }
            isStale = !onAccept(action, proposal)
            return .handled
        }
        .onChange(of: isChoosing, initial: true) { _, choosing in
            if !choosing { contentIsFocused = true }
        }
        .onExitCommand(perform: onClose)
        .onAppear {
            if let action = context.initialAction, ai.configuration.isReady { start(action) }
        }
        .onDisappear { run.cancel() }
        .task(id: isWaiting) {
            showsWaiting = false
            guard isWaiting, (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            showsWaiting = true
        }
        .onChange(of: run.phase) { _, phase in
            if case .ready = phase {
                AccessibilityNotification.Announcement(string("The proposal is ready.")).post()
            }
        }
    }

    // MARK: - Choosing

    private var chooser: some View {
        let rows = rows
        return Group {
            TextField(text: $query, prompt: Text("What should I do?")) { Text("AI instruction") }
                .textFieldStyle(.roundedBorder)
                // Said aloud: a bordered field shows no label of its own, only its placeholder.
                .accessibilityLabel(Text("AI instruction"))
                .focused($fieldIsFocused)
                .onSubmit { if rows.indices.contains(highlighted) { start(rows[highlighted]) } }
                .onKeyPress(.downArrow) { move(1, in: rows) }
                .onKeyPress(.upArrow) { move(-1, in: rows) }
                .onChange(of: query) { highlighted = 0 }
                .task {
                    try? await Task.sleep(for: .milliseconds(50))
                    fieldIsFocused = true
                }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element) { index, action in
                    row(action, isHighlighted: index == highlighted)
                        .onTapGesture { start(action) }
                }
            }

            footer(for: rows.indices.contains(highlighted) ? rows[highlighted] : nil)
        }
    }

    private func row(_ action: TextEditAction, isHighlighted: Bool) -> some View {
        HStack(spacing: Spacing.s) {
            if case .custom(let instruction) = action {
                Text("Instruction: “\(instruction)”")
            } else {
                Text(Self.title(of: action))
            }
            Spacer(minLength: 0)
        }
        .font(Typography.body)
        .lineLimit(1)
        .truncationMode(.tail)
        .foregroundStyle(isHighlighted ? Palette.textOnHighlight : Palette.textPrimary)
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.s)
        .background(isHighlighted ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: Radius.small))
        .contentShape(Rectangle())
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityAddTraits(.isButton)
    }

    private func move(_ step: Int, in rows: [TextEditAction]) -> KeyPress.Result {
        guard !rows.isEmpty else { return .handled }
        highlighted = min(max(highlighted + step, 0), rows.count - 1)
        return .handled
    }

    // MARK: - Proposal

    @ViewBuilder
    private func proposal(action: TextEditAction, text: String, isReady: Bool) -> some View {
        header(action)

        if text.isEmpty {
            // Nothing for the first moment; then a quiet sign that the answer is on its way.
            ProgressView()
                .controlSize(.small)
                .opacity(showsWaiting ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(!showsWaiting)
        } else {
            ScrollView {
                Text(verbatim: text)
                    .font(Typography.body)
                    .foregroundStyle(Palette.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(Text("Proposal"))
                    .accessibilityValue(Text(verbatim: text))
            }
            .frame(maxHeight: Layout.AIEdit.maxProposalHeight)
            .fixedSize(horizontal: false, vertical: true)
        }

        if isStale {
            Text("The text has changed. Try again.")
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
        }

        footer(for: action)

        HStack(spacing: Spacing.s) {
            Spacer(minLength: 0)
            retryButton
            Button {
                isStale = !onAccept(action, text)
            } label: {
                Text(action == .suggestTitle && context.titleIsInserted ? "Insert" : "Replace")
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!isReady)
        }
    }

    private var retryButton: some View {
        Button("Try Again") {
            isStale = false
            run.retry()
        }
        .keyboardShortcut("r", modifiers: .command)
    }

    // MARK: - Shared pieces

    /// The chosen action — for a free instruction, its text — as a quiet first line.
    private func header(_ action: TextEditAction) -> some View {
        Group {
            if case .custom(let instruction) = action {
                Text(verbatim: instruction)
            } else {
                Text(Self.title(of: action))
            }
        }
        .font(Typography.small)
        .foregroundStyle(Palette.textSecondary)
        .lineLimit(2)
    }

    /// What is sent and where: the scope, the model and the server (DESIGN.md §7).
    private func footer(for action: TextEditAction?) -> some View {
        let scope = action == .suggestTitle ? context.titleScope : context.scope
        var parts = [string(scope.name)]
        if case .ready(let endpoint, let model) = ai.configuration.state {
            parts += [model, endpoint.displayName]
        }
        return Text(verbatim: parts.joined(separator: " · "))
            .font(Typography.small)
            .foregroundStyle(Palette.textTertiary)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    /// One line saying what is wrong, and what can be done about it.
    @ViewBuilder
    private func message(_ text: LocalizedStringResource, offersSettings: Bool, offersRetry: Bool) -> some View {
        Text(text)
            .font(Typography.body)
            .foregroundStyle(Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: Spacing.s) {
            Spacer(minLength: 0)
            if offersRetry { retryButton }
            if offersSettings {
                Button("Open Settings") {
                    onClose()
                    onOpenSettings()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: - Helpers

    /// The field and the list are showing.
    private var isChoosing: Bool {
        ai.configuration.isReady && run.phase == .choosing
    }

    private var isWaiting: Bool {
        if case .running(_, let text) = run.phase { text.isEmpty } else { false }
    }

    private func start(_ action: TextEditAction) {
        isStale = false
        if action != .suggestTitle, context.isTooLong { return }
        let source = action == .suggestTitle ? context.titleText : context.text
        run.start(action, on: source)
    }

    static func title(of action: TextEditAction) -> LocalizedStringResource {
        switch action {
        case .fix: "Fix"
        case .improve: "Improve"
        case .shorten: "Shorten"
        case .expand: "Expand"
        case .translate: "Translate"
        case .suggestTitle: "Suggest Title"
        case .custom(let instruction): "\(instruction)"
        }
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}

/// What ⌘J acts on right now; published by the detail that is on screen.
struct AIEditTarget {
    /// Whether there is any text to edit.
    let isAvailable: Bool
    let open: () -> Void
    /// Suggests a title at once; `nil` when there is nothing to suggest one from.
    let suggestTitle: (() -> Void)?
}

extension FocusedValues {
    @Entry var aiEditTarget: AIEditTarget?
}
