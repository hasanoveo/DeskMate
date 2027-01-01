import Core
import DesignSystem
import SwiftUI

/// The Settings window (⌘,): standard macOS settings — General, Tasks, Data, AI, Agent and Integrations.
struct SettingsView: View {
    @Environment(SettingsRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.pane) {
            Tab("General", systemImage: "gearshape", value: SettingsPane.general) {
                GeneralSettingsView()
            }
            Tab("Tasks", systemImage: "checklist", value: SettingsPane.tasks) {
                TasksSettingsView()
            }
            Tab("Data", systemImage: "externaldrive", value: SettingsPane.data) {
                DataSettingsView()
            }
            // Where AI requests go — for the agent and for ⌘J alike (plan 008, 010).
            Tab("AI", systemImage: "cpu", value: SettingsPane.ai) {
                AgentSettingsView()
            }
            // How the agent behaves between conversations (plan 011): its own pane, so each pane fits
            // on the screen; the icon is the agent's, as on the toolbar.
            Tab("Agent", systemImage: "sparkles", value: SettingsPane.agent) {
                MemorySettingsView()
            }
            Tab("Integrations", systemImage: "puzzlepiece.extension", value: SettingsPane.integrations) {
                IntegrationsSettingsView()
            }
        }
        .frame(width: Layout.Settings.width)
    }
}

/// Language and appearance. Changes apply immediately; there is no Save button.
struct GeneralSettingsView: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Picker(selection: $settings.language) {
                Text("System").tag(AppLanguage.system)
                ForEach(AppLanguage.allCases.filter { $0 != .system }) { language in
                    Text(verbatim: language.endonym ?? language.rawValue).tag(language)
                }
            } label: {
                Text("Language")
                Text("Menus change after DeskMate is reopened.")
            }

            Picker(selection: $settings.appearance) {
                Text("System").tag(AppAppearance.system)
                Text("Light").tag(AppAppearance.light)
                Text("Dark").tag(AppAppearance.dark)
            } label: {
                Text("Appearance")
                Text("System follows the macOS setting.")
            }

            Picker(selection: $settings.noteTextSize) {
                Text("Standard").tag(NoteTextSize.standard)
                Text("Large").tag(NoteTextSize.large)
                Text("Larger").tag(NoteTextSize.larger)
            } label: {
                Text("Text size")
                Text("The text of notes and of tasks’ notes.")
            }

            Toggle(isOn: $settings.linkPreviews) {
                Text("Link previews")
                Text("A web address alone on its line in a note shows the site's picture and title. For this, DeskMate asks the site.")
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: settings.appearance) { _, appearance in
            SettingsEffects.apply(appearance)
        }
        .onChange(of: settings.language) { _, language in
            SettingsEffects.apply(language)
        }
        .onChange(of: settings.noteTextSize) { _, size in
            SettingsEffects.apply(size)
        }
    }
}
