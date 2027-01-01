import Core
import Foundation

/// What the widget extension knows about its app (plan 032): the app group, the address scheme
/// and the snapshot the app writes. All of it comes from the extension's `Info.plist`, which the
/// build fills in from the project's settings — nothing here is fixed (CLAUDE.md §7).
enum WidgetEnvironment {
    private static func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    static var group: String { value(WidgetShared.appGroupKey) }
    /// The app's address scheme, `deskmate` unless the build changed it.
    static var scheme: String { value("DeskMateURLScheme") }
    /// The app's bundle identifier.
    static var appID: String { value("DeskMateAppID") }

    /// The app group folder; `nil` without one (a build without a certificate, V20).
    static var groupFolder: URL? {
        group.isEmpty ? nil : FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    /// The snapshot the app wrote last; `nil` before the app has written one.
    static func snapshot() -> WidgetSnapshot? {
        guard let file = groupFolder?.appending(path: WidgetSnapshot.fileName),
              let data = try? Data(contentsOf: file)
        else { return nil }
        return WidgetSnapshot.decoded(from: data)
    }

    /// Tasks completed in a widget that the app has not applied yet: shown as completed (V16).
    static func pendingCompletions() -> Set<UUID> {
        guard let groupFolder else { return [] }
        return Set(WidgetCompletionQueue(groupFolder: groupFolder).pending())
    }

    /// The app the extension lives in: `DeskMate.app/Contents/PlugIns/DeskMateWidgets.appex` → `DeskMate.app`.
    static var appURL: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    static func url(_ link: WidgetLink) -> URL {
        link.url(scheme: scheme)
    }
}
