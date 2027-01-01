import SwiftUI

/// Removes standard menu items that have no use yet, so no menu item is dead.
/// The Edit menu is back since Plan 002 (tasks are edited and undone).
struct UnusedCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .help) {}
    }
}
