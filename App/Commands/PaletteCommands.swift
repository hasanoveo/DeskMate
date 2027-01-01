import Core
import SwiftUI

/// Opens the ⌘K palette: View → Command Palette (⌘K) and Edit → Find… (⌘F) (Q2), and the agent
/// panel: View → Agent Panel (⇧⌘J). The main window comes to the front first, so both work from any window.
/// While the keyboard is in the text of a note or of a task's notes, Find… searches that text
/// instead, with Find Next (⌘G) and Find Previous (⇧⌘G) (plan 018).
struct PaletteCommands: Commands {
    let navigator: AppNavigator
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.markdownFinder) private var finder

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            Button("Command Palette") {
                if navigator.palette.isPresented {
                    navigator.palette.dismiss()
                } else {
                    open()
                }
            }
            .keyboardShortcut("k", modifiers: .command)
            // Checked while the panel is open (plan 009, Q6).
            Toggle("Agent Panel", isOn: Binding(
                get: { navigator.agent.isPresented },
                set: { isOn in
                    if isOn {
                        navigator.agent.present()
                        openWindow(id: WindowID.main)
                    } else {
                        navigator.agent.dismiss()
                    }
                }
            ))
            .keyboardShortcut("j", modifiers: [.command, .shift])
            // The people popup (plan 029, A4); again closes it.
            Button("People") {
                if navigator.palette.isPresented, navigator.palette.people != nil {
                    navigator.palette.dismiss()
                } else {
                    navigator.palette.presentPeople()
                    openWindow(id: WindowID.main)
                }
            }
            .keyboardShortcut("a", modifiers: [.command, .option])
            Divider()
            // The graph of links (plan 023): enabled while its section is shown.
            Button("Zoom In") { navigator.graph.zoomIn() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!navigator.graph.isShown)
            Button("Zoom Out") { navigator.graph.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!navigator.graph.isShown)
            Button("Show All") { navigator.graph.fit() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(!navigator.graph.isShown)
            // The graph's filter (plan 028): its picker of projects and tags.
            Button("Filter…") { navigator.graph.presentFilter() }
                .keyboardShortcut("f", modifiers: [.command, .option])
                .disabled(!navigator.graph.canFilter)
            // The graph's layers (plan 029, P19): checked while shown; no shortcut.
            layerToggle("Show People", .people)
            layerToggle("Show Tags", .tags)
            layerToggle("Show Projects", .projects)
            Divider()
        }
        // Replaces the text Find submenu: search is the palette — and, in a text, the text's own
        // find bar. The item keeps its name; what it searches follows the keyboard (D-056).
        CommandGroup(replacing: .textEditing) {
            Button("Find…") {
                if let finder { finder.perform(.showFindInterface) } else { open() }
            }
            .keyboardShortcut("f", modifiers: .command)
            Button("Find Next") { finder?.perform(.nextMatch) }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(finder == nil)
            Button("Find Previous") { finder?.perform(.previousMatch) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(finder == nil)
        }
    }

    private func layerToggle(_ title: LocalizedStringKey, _ layer: GraphLayers) -> some View {
        Toggle(title, isOn: Binding(
            get: { navigator.graph.layers.contains(layer) },
            set: { _ in navigator.graph.toggle(layer) }
        ))
        .disabled(!navigator.graph.canFilter)
    }

    private func open() {
        navigator.palette.present()
        openWindow(id: WindowID.main)
    }
}
