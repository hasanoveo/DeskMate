import AppKit

/// Keeps the empty Help menu out of the menu bar (plan 006, T16).
///
/// `UnusedCommands` empties the menu, but SwiftUI still shows its title — a dead item
/// (DESIGN.md §2). The item is hidden, not removed: SwiftUI keeps its own list of the menu
/// bar's items and rebuilds them when commands change, so the item is hidden again
/// whenever the main menu changes.
@MainActor
final class HelpMenuRemover {
    private var observers: [any NSObjectProtocol] = []

    func start() {
        hide()
        // Any menu may report here; only the main menu's Help item is looked at.
        for name in [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.visibleHelpItem != nil else { return }
                    // After the menu has finished changing, not in the middle of it.
                    DispatchQueue.main.async { self.hide() }
                }
            })
        }
    }

    private var visibleHelpItem: NSMenuItem? {
        guard let help = NSApp.helpMenu else { return nil }
        return NSApp.mainMenu?.items.first { $0.submenu === help && !$0.isHidden }
    }

    private func hide() {
        visibleHelpItem?.isHidden = true
    }
}
