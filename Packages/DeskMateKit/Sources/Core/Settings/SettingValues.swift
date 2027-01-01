import Foundation

/// Interface language. `system` follows the macOS language list.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case azerbaijani = "az"
    case english = "en"

    public var id: String { rawValue }

    /// Language code to use, or `nil` to follow the system.
    public var languageCode: String? {
        self == .system ? nil : rawValue
    }
}

/// How large the text of notes and of tasks' notes is (plan 018). `standard` is the system's
/// own text size; lists, menus and the PDF do not follow this setting.
public enum NoteTextSize: String, CaseIterable, Identifiable, Sendable {
    case standard
    case large
    case larger

    public var id: String { rawValue }

    /// How many times the system's text size the text is: 13, 15 and 17 pt where the system's is 13.
    public var scale: Double {
        switch self {
        case .standard: 1
        case .large: 15.0 / 13
        case .larger: 17.0 / 13
        }
    }
}

/// Light or dark appearance. `system` follows the macOS setting.
public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }
}
