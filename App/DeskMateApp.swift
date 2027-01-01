import Agent
import Core
import DesignSystem
import MCP
import Storage
import SwiftUI

@main
struct DeskMateApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var settings: SettingsStore
    @State private var ai: AIService
    /// The one conversation with the agent; finished answers are saved for the chosen retention (plan 011).
    @State private var conversation: AgentConversation
    /// What the agent remembers (plan 011).
    @State private var memoryStore: AgentMemoryStore?
    /// Saved conversations and the sweeper that deletes them when their time is up (plan 011).
    @State private var chatHistory: ChatHistoryStore?
    @State private var chatSweeper: ChatRetentionSweeper?
    /// Where the agent's changes go (plan 010).
    @State private var agentWriter: AppAgentWriter
    /// The model check (plan 010, Q10): one for the app, so it goes on while Settings is closed.
    @State private var modelCheck = ModelCheck()
    @State private var settingsRouter = SettingsRouter()
    /// Whether locked notes are open: closed at launch, when the Mac locks or sleeps (plan 015).
    @State private var noteLock: NoteLock
    @State private var taskStore: TaskStore?
    @State private var navigator: AppNavigator
    /// Deadline reminders; `nil` when the database could not be opened.
    @State private var reminders: ReminderScheduler?
    /// The widgets' snapshot and their completions (plan 032); `nil` without a database.
    @State private var widgets: WidgetBridge?
    private let database: AppDatabase?

    init() {
        TaskSharing.removeTemporaryFiles()
        database = DatabaseBootstrap.open()
        let taskStore = database.map(TaskStore.init)
        _taskStore = State(initialValue: taskStore)
        let settings = SettingsStore()
        SettingsEffects.apply(settings.appearance)
        SettingsEffects.apply(settings.language)
        SettingsEffects.apply(settings.noteTextSize)
        _settings = State(initialValue: settings)
        // Images, files and link previews of the editors (plan 016).
        NoteEmbeds.shared.configure(database: database, settings: settings)
        let ai = AIService(settings: settings)
        _ai = State(initialValue: ai)
        let memoryStore = database.map { AgentMemoryStore($0) }
        _memoryStore = State(initialValue: memoryStore)
        let chatHistory = database.map(ChatHistoryStore.init)
        _chatHistory = State(initialValue: chatHistory)
        let sweeper = chatHistory.map { ChatRetentionSweeper(store: $0, retention: { settings.chatRetention }) }
        sweeper?.start()
        _chatSweeper = State(initialValue: sweeper)
        let writer = AppAgentWriter(store: taskStore, memoryStore: memoryStore)
        _agentWriter = State(initialValue: writer)
        _conversation = State(initialValue: AgentConversation(
            makeProvider: { try ai.provider() },
            data: AppAgentData(store: taskStore, settings: settings),
            writer: writer,
            // What the model of the moment may do: its check's result, or only reading (T14, T17).
            capability: { ModelCheckRecords(json: settings.agentModelChecks).capability(for: ai.configuration) },
            memory: memoryStore == nil ? nil : writer,
            memoryEnabled: { settings.agentMemoryEnabled },
            instructions: { settings.agentInstructions },
            archive: AppChatArchive(store: chatHistory, settings: settings),
            cutOffAnswer: {
                var resource: LocalizedStringResource =
                    "I could not finish everything — what was done is above. Ask again for the rest."
                resource.locale = settings.language.locale
                return String(localized: resource)
            }
        ))
        // Outside apps such as Claude, through the MCP helper (plan 025).
        MCPResponder.shared.configure(server: MCPServer(
            name: "deskmate",
            version: AppVersion.marketing(from: Bundle.main.infoDictionary) ?? "0",
            instructions: MCPResponder.instructions,
            toolbox: AgentToolbox(
                access: { await MainActor.run { settings.mcpAccess } },
                data: AppAgentData(store: taskStore, settings: settings),
                writer: AppAgentWriter(store: taskStore, externalBeside: writer),
                reads: AgentReadLog()
            )
        ))
        _reminders = State(initialValue: taskStore.map { ReminderScheduler(store: $0, settings: settings) })
        _widgets = State(initialValue: taskStore.map { WidgetBridge(store: $0, settings: settings, writer: writer) })
        let navigator = AppNavigator()
        _navigator = State(initialValue: navigator)
        NotificationResponder.shared.configure(store: taskStore, navigator: navigator)
        let noteLock = NoteLock()
        _noteLock = State(initialValue: noteLock)
        LinkResponder.shared.configure(store: taskStore, navigator: navigator, noteLock: noteLock)
    }

    var body: some Scene {
        // A single main window: no "New Window", frame restored by the system.
        Window(Text(verbatim: "DeskMate"), id: WindowID.main) {
            MainView()
                .environment(settings)
                .environment(ai)
                .environment(conversation)
                .environment(agentWriter)
                .environment(modelCheck)
                .environment(settingsRouter)
                .environment(noteLock)
                .environment(\.appDatabase, database)
                .environment(\.taskStore, taskStore)
                .environment(\.agentMemoryStore, memoryStore)
                .environment(\.chatHistory, chatHistory)
                .environment(\.chatSweeper, chatSweeper)
                .environment(\.navigator, navigator)
                .environment(\.locale, settings.language.locale)
        }
        .defaultSize(width: Layout.Window.defaultWidth, height: Layout.Window.defaultHeight)
        .windowResizability(.contentMinSize)
        .commands {
            AboutCommands()
            PaletteCommands(navigator: navigator)
            SidebarCommands()
            SectionCommands()
            TaskCommands()
            NoteCommands(navigator: navigator)
            MarkdownCommands()
            UnusedCommands()
        }

        // A single small About window; opening it again brings it to the front.
        Window(Text("About DeskMate"), id: WindowID.about) {
            AboutView()
                .environment(\.locale, settings.language.locale)
                .windowMinimizeBehavior(.disabled)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultPosition(.center)
        .commandsRemoved()

        Settings {
            SettingsView()
                .environment(settings)
                .environment(ai)
                .environment(modelCheck)
                .environment(settingsRouter)
                .environment(noteLock)
                .environment(\.appDatabase, database)
                .environment(\.taskStore, taskStore)
                .environment(\.agentMemoryStore, memoryStore)
                .environment(\.chatHistory, chatHistory)
                .environment(\.chatSweeper, chatSweeper)
                .environment(conversation)
                .environment(\.reminderScheduler, reminders)
                .environment(\.locale, settings.language.locale)
        }
    }
}

enum WindowID {
    static let main = "main"
    static let about = "about"
}
