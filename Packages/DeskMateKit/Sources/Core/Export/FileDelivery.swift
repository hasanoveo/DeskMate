import Foundation

/// Puts a finished file or folder where the user asked for it (plan 006).
///
/// Backups and exports are made in the app's own temporary folder first and placed in one
/// step: under App Sandbox the app may touch only the place the user picked, and what the
/// user gets is never half-written.
public enum FileDelivery {
    /// Puts `item` at `url`, replacing what is there — the save panel has asked the user
    /// about that. When it fails, nothing new stays at `url`. `item` itself may be moved away.
    public static func place(_ item: URL, at url: URL) throws {
        let files = FileManager.default
        if files.fileExists(atPath: url.path) {
            _ = try files.replaceItemAt(url, withItemAt: item)
            return
        }
        do {
            try files.copyItem(at: item, to: url)
        } catch {
            try? files.removeItem(at: url)
            throw error
        }
    }
}
