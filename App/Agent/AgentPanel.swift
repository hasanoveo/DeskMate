import AppKit
import Agent
import AI
import Core
import DesignSystem
import SwiftUI

/// The agent panel (DESIGN.md §7, plan 009): the conversation and the message field. No title, avatar
/// or decoration.
struct AgentPanel: View {
    let model: AgentPanelModel
    /// The task or note open in the window: named in the question and in the footer (Q4).
    let screenItem: AgentItem?
    /// Whether the detail is shown beside the panel; when it is not, opening an item closes the panel.
    let showsDetail: Bool
    @Environment(\.navigator) private var navigator
    @Environment(AIService.self) private var ai
    @Environment(AgentConversation.self) private var conversation
    @Environment(SettingsStore.self) private var settings
    @Environment(SettingsRouter.self) private var settingsRouter
    @Environment(\.openSettings) private var openSettings
    @Environment(\.locale) private var locale
    @Environment(\.chatHistory) private var chatHistory
    @State private var draft = ""
    @State private var showsChats = false
    /// The saved chat to open once its list has closed: a change made while a popover closes is lost
    /// (D-082).
    @State private var chatToOpen: UUID?
    /// A new message field after each question: a field cleared from code may keep its own text and
    /// hand the next typing to `draft` late, so Return would find it empty.
    @State private var fieldGeneration = 0
    @FocusState private var isInputFocused: Bool

    private static let bottomID = "agent.bottom"

    /// What the model was found to do (plan 010, T14, T17); `nil` while it has not been checked.
    private var modelCheck: ModelCheckRecords.Record? {
        ModelCheckRecords(json: settings.agentModelChecks).record(for: ai.configuration)
    }

    /// What the agent may do with the model of the moment.
    private var capability: AgentCapability {
        ModelCheckRecords(json: settings.agentModelChecks).capability(for: ai.configuration)
    }

    /// The agent waits for a yes or a no in the panel.
    private var isAsking: Bool { conversation.turns.last?.pendingConfirmation != nil }

    var body: some View {
        VStack(spacing: 0) {
            if conversation.turns.isEmpty {
                // Before the first question; not while there is no AI to ask.
                if ai.configuration.isReady { emptyState } else { Spacer(minLength: 0) }
            } else {
                messages
            }
            Divider()
            if ai.configuration.isReady {
                input
            } else {
                notConfigured
            }
        }
        .frame(maxHeight: .infinity)
        .onChange(of: model.focusRequest, initial: true) { focusInput() }
        // After a yes or a no, the keyboard is back in the message field.
        .onChange(of: isAsking) { _, asking in if !asking { focusInput() } }
        // Closing the panel is a no (plan 010, T7).
        .onDisappear { conversation.decline() }
        .onChange(of: model.pendingQuestion, initial: true) { askPendingQuestion() }
        .onChange(of: showsChats) { _, shows in
            guard !shows, let id = chatToOpen else { return }
            chatToOpen = nil
            DispatchQueue.main.async {
                conversation.open(id)
                focusInput()
            }
        }
        .onChange(of: conversation.turns.last?.status) { _, status in
            if status == .done {
                AccessibilityNotification.Announcement(string("The answer is ready.")).post()
            }
        }
    }

    // MARK: Conversation

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.l) {
                    ForEach(conversation.turns) { turn in
                        AgentTurnView(
                            turn: turn,
                            isLast: turn.id == conversation.turns.last?.id,
                            onRetry: { conversation.retry() },
                            onOpenSettings: showAgentSettings,
                            onOpenMemory: showMemorySettings,
                            onOpen: open,
                            onConfirm: { conversation.confirm() },
                            onDecline: { conversation.decline() }
                        )
                    }
                    Color.clear.frame(height: 1).id(Self.bottomID)
                }
                .padding(Spacing.m)
            }
            // New text keeps the end in view.
            .onChange(of: conversation.turns.count) { scrollToEnd(proxy) }
            .onChange(of: conversation.turns.last?.answer) { scrollToEnd(proxy) }
            .onChange(of: conversation.turns.last?.status) { scrollToEnd(proxy) }
            .onChange(of: isAsking) { scrollToEnd(proxy) }
            .onAppear { scrollToEnd(proxy) }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        proxy.scrollTo(Self.bottomID, anchor: .bottom)
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Text("Ask about your tasks and notes.")
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
            // An unchecked model only reads (Q11): say how to let it make changes.
            if modelCheck == nil {
                Text("To let the Agent make changes, check the model in Settings.")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
                Button("Open Settings", action: showAgentSettings)
                    .controlSize(.small)
            }
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Instead of the field when Settings → AI has no server or model (D-085).
    private var notConfigured: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(AIText.message(for: .notConfigured))
                .font(Typography.body)
                .foregroundStyle(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button("Open Settings", action: showAgentSettings)
            }
        }
        .padding(Spacing.m)
    }

    // MARK: Message field

    private var input: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .bottom, spacing: Spacing.s) {
                TextField("Message the Agent…", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Typography.body)
                    // Grows with the text up to a few lines, then scrolls inside.
                    .lineLimit(1...Layout.Agent.inputMaxLines)
                    .focused($isInputFocused)
                    // While the agent asks to confirm, Return and Escape answer it (Q5).
                    .disabled(isAsking)
                    .id(fieldGeneration)
                    .accessibilityLabel(Text("Message to the Agent"))
                    // ↩ sends. ⇧↩ (like ⌥↩) starts a new line, through the field's own editing so the
                    // text and the cursor stay in step.
                    .onSubmit(send)
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.shift) else { return .ignored }
                        NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
                        return .handled
                    }
                    // Esc stops an answer being written; otherwise the keyboard goes back.
                    .onExitCommand {
                        if conversation.isWorking { conversation.stop() } else { model.returnFocus() }
                    }
                mainButton
            }
            footer
        }
        .padding(Spacing.m)
    }

    /// The one main action: Send, or Stop while an answer is being written.
    @ViewBuilder private var mainButton: some View {
        if conversation.isWorking {
            Button { conversation.stop() } label: {
                Image(systemName: "stop.circle.fill").font(Typography.title)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.textSecondary)
            .help(Text("Stop"))
            .accessibilityLabel(Text("Stop"))
        } else {
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(Typography.title)
            }
            .buttonStyle(.plain)
            .foregroundStyle(canSend ? Palette.accent : Palette.textTertiary)
            .disabled(!canSend)
            .help(Text("Send"))
            .accessibilityLabel(Text("Send"))
        }
    }

    /// Where the question goes (DESIGN.md §7): model · server; and "New Chat" once there is one.
    private var footer: some View {
        HStack(spacing: Spacing.s) {
            // A long title is shortened on its own; the model and the server stay whole.
            HStack(spacing: 0) {
                if let screenItem {
                    Text(verbatim: "“")
                    Text(verbatim: screenItem.title).lineLimit(1).truncationMode(.tail)
                    Text(verbatim: "” · ")
                }
                Text(verbatim: destination)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(1)
            }
            .font(Typography.small)
            .foregroundStyle(Palette.textTertiary)
            // Read as one line, not in pieces.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spokenDestination))
            .accessibilityAddTraits(.isStaticText)
            Spacer(minLength: 0)
            // Saved chats (plan 011): only while chats are kept and there is one to open.
            if let chatHistory, settings.chatRetention != .off, !chatHistory.chats.isEmpty {
                Button { showsChats.toggle() } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.textSecondary)
                .disabled(conversation.isWorking)
                .help(Text("Saved Chats"))
                .accessibilityLabel(Text("Saved Chats"))
                .popover(isPresented: $showsChats, arrowEdge: .top) {
                    AgentChatsList(history: chatHistory) { id in
                        chatToOpen = id
                        showsChats = false
                    }
                    .environment(conversation)
                    .environment(\.locale, locale)
                }
            }
            if !conversation.turns.isEmpty {
                Button { conversation.reset() } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.textSecondary)
                .help(Text("New Chat"))
                .accessibilityLabel(Text("New Chat"))
            }
        }
    }

    /// Where the question goes: the model and the server (the item on screen is shown before them),
    /// and what the agent may do when it is less than everything (plan 010).
    private var destination: String {
        guard case let .ready(endpoint, model) = ai.configuration.state else { return "" }
        var parts = [model, endpoint.displayName]
        switch capability {
        case .full: break
        case .readOnly: parts.append(string("read only"))
        case .chatOnly: parts.append(string("chat only"))
        }
        return parts.joined(separator: " · ")
    }

    private var spokenDestination: String {
        ([screenItem.map { "“\($0.title)”" }, destination] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }

    /// Opens an item the agent read. Without the detail beside the panel, the panel makes way; the
    /// conversation stays.
    private func open(_ ref: ItemRef) {
        switch ref {
        case let .task(id): navigator?.go(to: .task(id))
        case let .note(id): navigator?.go(to: .note(id))
        }
        if !showsDetail { model.dismiss() }
    }

    private var canSend: Bool {
        draft.contains(where: { !$0.isWhitespace }) && !conversation.isWorking
    }

    /// What is in the field right now. Typing that lands while the conversation redraws can reach
    /// `draft` late (Return would then find it empty), so the field's own editor is read when it has
    /// the keyboard.
    private var typedText: String {
        if isInputFocused, let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor {
            return editor.string
        }
        return draft
    }

    private func send() {
        let text = typedText
        guard text.contains(where: { !$0.isWhitespace }), !conversation.isWorking else { return }
        conversation.send(text, screenItem: screenItem)
        draft = ""
        fieldGeneration += 1
        DispatchQueue.main.async { isInputFocused = true }
    }

    /// A question from ⌘K: sent with the item on screen. While an answer is being written, or without
    /// a server, it waits in the field instead of being lost.
    private func askPendingQuestion() {
        guard let question = model.pendingQuestion else { return }
        model.pendingQuestion = nil
        if ai.configuration.isReady, !conversation.isWorking {
            conversation.send(question, screenItem: screenItem)
        } else {
            draft = question
        }
    }

    private func showAgentSettings() {
        settingsRouter.pane = .ai
        openSettings()
    }

    private func showMemorySettings() {
        settingsRouter.pane = .agent
        openSettings()
    }

    private func focusInput() {
        guard model.isPresented, ai.configuration.isReady else { return }
        DispatchQueue.main.async { isInputFocused = true }
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
