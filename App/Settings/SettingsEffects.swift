import AppKit
import Core
import DesignSystem

/// Applies settings to the running app. Called at launch and whenever a setting changes.
@MainActor
enum SettingsEffects {
    static func apply(_ appearance: AppAppearance) {
        NSApplication.shared.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// Window content switches through the `locale` environment right away; menus and
    /// other system-resolved strings follow `AppleLanguages` from the next launch.
    static func apply(_ language: AppLanguage) {
        if let code = language.languageCode {
            UserDefaults.standard.set([code], forKey: appleLanguagesKey)
        } else {
            UserDefaults.standard.removeObject(forKey: appleLanguagesKey)
        }
    }

    /// The text of notes and of tasks' notes takes the chosen size at once, in open editors too
    /// (plan 018).
    static func apply(_ textSize: NoteTextSize) {
        guard Typography.Editor.scale != textSize.scale else { return }
        Typography.Editor.scale = textSize.scale
        NotificationCenter.default.post(name: MarkdownTextEditor.typographyDidChange, object: nil)
    }

    private static let appleLanguagesKey = "AppleLanguages"
}

extension AppLanguage {
    /// Locale for window content: the chosen language, or the best match for the
    /// system language list among the app's localizations.
    var locale: Locale {
        if let languageCode {
            return Locale(identifier: languageCode)
        }
        let systemLanguages = UserDefaults.standard
            .persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
            ?? Locale.preferredLanguages
        let match = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: systemLanguages).first
        return Locale(identifier: match ?? "en")
    }

    /// The language's own name ("Azərbaycan", "English"); `nil` for `system`.
    var endonym: String? {
        guard let languageCode else { return nil }
        let own = Locale(identifier: languageCode)
        return own.localizedString(forLanguageCode: languageCode)?.capitalized(with: own)
    }
}
