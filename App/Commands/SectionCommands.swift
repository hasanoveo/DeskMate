import Core
import SwiftUI

/// View menu items for the four sections, ⌘1–⌘4 in sidebar order.
struct SectionCommands: Commands {
    @AppStorage(StateKey.selectedSection) private var storedSection: String = AppSection.today.rawValue
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                Button(String(localized: section.titleResource)) {
                    storedSection = section.rawValue
                    openWindow(id: WindowID.main)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Divider()
        }
    }
}
