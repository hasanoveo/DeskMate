/// The app's version as shown to the user (the "About" window).
public enum AppVersion {
    /// The marketing version ("0.1") from a bundle's Info.plist dictionary.
    /// Returns nil when it is missing or blank, so the caller can hide the line.
    public static func marketing(from info: [String: Any]?) -> String? {
        guard let value = info?["CFBundleShortVersionString"] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
