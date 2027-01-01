import Foundation
import Observation

/// A typed key for one setting, with the value used when nothing is stored.
public struct SettingKey<Value: RawRepresentable & Sendable>: Sendable where Value.RawValue == String {
    public let name: String
    public let defaultValue: Value

    public init(_ name: String, default defaultValue: Value) {
        self.name = name
        self.defaultValue = defaultValue
    }
}

public extension SettingKey where Value == AppLanguage {
    static let language = SettingKey("settings.language", default: .system)
}

public extension SettingKey where Value == AppAppearance {
    static let appearance = SettingKey("settings.appearance", default: .system)
}

public extension SettingKey where Value == NoteTextSize {
    static let noteTextSize = SettingKey("settings.notes.textSize", default: .standard)
}

public extension SettingKey where Value == ReminderLead {
    static let reminderLead = SettingKey("settings.reminders.lead", default: .atTime)
}

public extension SettingKey where Value == TimeOfDay {
    static let untimedReminderTime = SettingKey("settings.reminders.untimedTime", default: ReminderSettings.defaultUntimedTime)
}

public extension SettingKey where Value == ChatRetention {
    /// How long conversations with the agent are kept (plan 011, Q6).
    static let chatRetention = SettingKey("settings.agent.chatRetention", default: .week)
}

public extension SettingKey where Value == MCPAccess {
    /// What an MCP client such as Claude may do in the app (plan 025, Q4).
    static let mcpAccess = SettingKey("settings.integrations.mcp.access", default: .off)
}

public extension SettingKey where Value == LinkedNotesInExport {
    static let pdfLinkedNotes = SettingKey("settings.pdf.linkedNotes", default: .titles)
}

/// A typed key for an on/off setting.
public struct FlagKey: Sendable {
    public let name: String
    public let defaultValue: Bool

    public init(_ name: String, default defaultValue: Bool) {
        self.name = name
        self.defaultValue = defaultValue
    }

    public static let remindersEnabled = FlagKey("settings.reminders.enabled", default: true)
    /// Whether web addresses in notes show a preview card, fetched from the site (plan 016).
    public static let linkPreviews = FlagKey("settings.notes.linkPreviews", default: true)
    /// Whether the agent reads and keeps its memory (plan 011, Q4).
    public static let agentMemory = FlagKey("settings.agent.memoryEnabled", default: true)
}

/// A typed key for a setting the user types as text; empty until they do.
public struct TextKey: Sendable {
    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    /// The address of the AI server (Plan 008). Nothing is built in: the user writes it in Settings.
    public static let agentServerAddress = TextKey("settings.agent.serverAddress")
    /// The model's name on that server.
    public static let agentModel = TextKey("settings.agent.model")
    /// The results of model checks (Plan 010, T17), as JSON the Agent module reads; not typed by the user.
    public static let agentModelChecks = TextKey("settings.agent.modelChecks")
    /// The user's own instructions to the agent (plan 021), sent after its built-in rules.
    public static let agentInstructions = TextKey("settings.agent.instructions")
}

/// All user settings, typed and persisted in `UserDefaults`.
/// Changes are saved immediately; there is no "Save" step (DESIGN.md §1.7).
@MainActor
@Observable
public final class SettingsStore {
    @ObservationIgnored private let defaults: UserDefaults

    public var language: AppLanguage {
        didSet { write(language, for: .language) }
    }

    public var appearance: AppAppearance {
        didSet { write(appearance, for: .appearance) }
    }

    /// How large the text of notes and of tasks' notes is (plan 018).
    public var noteTextSize: NoteTextSize {
        didSet { write(noteTextSize, for: .noteTextSize) }
    }

    /// Whether deadline reminders are shown (Plan 004, Q10).
    public var remindersEnabled: Bool {
        didSet { defaults.set(remindersEnabled, forKey: FlagKey.remindersEnabled.name) }
    }

    /// Whether web addresses in notes show a preview card (plan 016); the site is asked for it.
    public var linkPreviews: Bool {
        didSet { defaults.set(linkPreviews, forKey: FlagKey.linkPreviews.name) }
    }

    /// How long before a timed deadline its reminder comes.
    public var reminderLead: ReminderLead {
        didSet { write(reminderLead, for: .reminderLead) }
    }

    /// When deadlines without a time are reminded of, on their day.
    public var untimedReminderTime: TimeOfDay {
        didSet { write(untimedReminderTime, for: .untimedReminderTime) }
    }

    /// How much of a task's linked notes its PDF and mail show (Plan 006, Q1).
    public var pdfLinkedNotes: LinkedNotesInExport {
        didSet { write(pdfLinkedNotes, for: .pdfLinkedNotes) }
    }

    /// Where AI requests go (Plan 008, Q11). Empty means AI is not set up.
    public var agentServerAddress: String {
        didSet { defaults.set(agentServerAddress, forKey: TextKey.agentServerAddress.name) }
    }

    /// The model asked on that server.
    public var agentModel: String {
        didSet { defaults.set(agentModel, forKey: TextKey.agentModel.name) }
    }

    /// What the model checks found (Plan 010, T17); read and written by `ModelCheckRecords`.
    public var agentModelChecks: String {
        didSet { defaults.set(agentModelChecks, forKey: TextKey.agentModelChecks.name) }
    }

    /// Whether the agent reads and keeps its memory (plan 011). Off keeps the memories as they are.
    public var agentMemoryEnabled: Bool {
        didSet { defaults.set(agentMemoryEnabled, forKey: FlagKey.agentMemory.name) }
    }

    /// The user's own instructions to the agent (plan 021): style and preferences, sent with every
    /// question after the built-in rules. At most `agentInstructionsLimit` characters.
    public var agentInstructions: String {
        didSet {
            if agentInstructions.count > Self.agentInstructionsLimit {
                agentInstructions = String(agentInstructions.prefix(Self.agentInstructionsLimit))
            }
            defaults.set(agentInstructions, forKey: TextKey.agentInstructions.name)
        }
    }

    /// Longest the agent's instructions get: enough for a few paragraphs, small beside the prompt.
    nonisolated public static let agentInstructionsLimit = 2_000

    /// How long conversations with the agent are kept (plan 011).
    public var chatRetention: ChatRetention {
        didSet { write(chatRetention, for: .chatRetention) }
    }

    /// What an MCP client such as Claude may do in the app (plan 025).
    public var mcpAccess: MCPAccess {
        didSet { write(mcpAccess, for: .mcpAccess) }
    }

    /// The reminder settings together, for the planner.
    public var reminderSettings: ReminderSettings {
        ReminderSettings(isEnabled: remindersEnabled, lead: reminderLead, untimedTime: untimedReminderTime)
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Self.read(.language, from: defaults)
        appearance = Self.read(.appearance, from: defaults)
        noteTextSize = Self.read(.noteTextSize, from: defaults)
        remindersEnabled = Self.read(.remindersEnabled, from: defaults)
        linkPreviews = Self.read(.linkPreviews, from: defaults)
        reminderLead = Self.read(.reminderLead, from: defaults)
        untimedReminderTime = Self.read(.untimedReminderTime, from: defaults)
        pdfLinkedNotes = Self.read(.pdfLinkedNotes, from: defaults)
        agentServerAddress = Self.read(.agentServerAddress, from: defaults)
        agentModel = Self.read(.agentModel, from: defaults)
        agentModelChecks = Self.read(.agentModelChecks, from: defaults)
        agentMemoryEnabled = Self.read(.agentMemory, from: defaults)
        agentInstructions = String(Self.read(.agentInstructions, from: defaults).prefix(Self.agentInstructionsLimit))
        chatRetention = Self.read(.chatRetention, from: defaults)
        mcpAccess = Self.read(.mcpAccess, from: defaults)
    }

    /// Stored text for `key`, or empty when missing or not text.
    static func read(_ key: TextKey, from defaults: UserDefaults) -> String {
        defaults.object(forKey: key.name) as? String ?? ""
    }

    /// Stored flag for `key`, or its default when missing or not a boolean.
    static func read(_ key: FlagKey, from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key.name) as? Bool ?? key.defaultValue
    }

    /// Stored value for `key`, or its default when missing or unreadable.
    static func read<Value>(_ key: SettingKey<Value>, from defaults: UserDefaults) -> Value {
        guard let raw = defaults.string(forKey: key.name), let value = Value(rawValue: raw) else {
            return key.defaultValue
        }
        return value
    }

    private func write<Value>(_ value: Value, for key: SettingKey<Value>) {
        defaults.set(value.rawValue, forKey: key.name)
    }
}
