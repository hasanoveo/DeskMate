import SwiftUI

/// Replaces the standard About item with our own About window (Plan 007, Q5).
/// The item is ours, so it is localized like our other menu items (D-014).
struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(String(localized: "About DeskMate")) {
                openWindow(id: WindowID.about)
            }
        }
    }
}
