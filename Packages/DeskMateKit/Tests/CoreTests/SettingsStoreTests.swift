import Foundation
import Testing
@testable import Core

@MainActor
@Suite struct SettingsStoreTests {
    /// A private defaults domain per test, removed afterwards.
    final class TemporaryDefaults {
        let name = "deskmate.tests.\(UUID().uuidString)"
        let defaults: UserDefaults

        init() { defaults = UserDefaults(suiteName: name)! }
        deinit { defaults.removePersistentDomain(forName: name) }
    }

    @Test func defaultsWhenNothingIsStored() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.language == .system)
        #expect(store.appearance == .system)
    }

    @Test func writesAreReadBackByANewStore() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        store.language = .azerbaijani
        store.appearance = .dark

        let reopened = SettingsStore(defaults: temp.defaults)
        #expect(reopened.language == .azerbaijani)
        #expect(reopened.appearance == .dark)
    }

    @Test func valuesAreStoredUnderStableKeys() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        store.language = .english
        store.appearance = .light
        #expect(temp.defaults.string(forKey: "settings.language") == "en")
        #expect(temp.defaults.string(forKey: "settings.appearance") == "light")
    }

    @Test func unknownStoredValueFallsBackToDefault() {
        let temp = TemporaryDefaults()
        temp.defaults.set("klingon", forKey: "settings.language")
        temp.defaults.set(42, forKey: "settings.appearance")
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.language == .system)
        #expect(store.appearance == .system)
    }

    /// Plan 018: the text size of notes.
    @Test func noteTextSizeDefaultsToStandardAndIsStored() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.noteTextSize == .standard)
        store.noteTextSize = .larger
        #expect(temp.defaults.string(forKey: "settings.notes.textSize") == "larger")
        #expect(SettingsStore(defaults: temp.defaults).noteTextSize == .larger)
        temp.defaults.set("huge", forKey: "settings.notes.textSize")
        #expect(SettingsStore(defaults: temp.defaults).noteTextSize == .standard)
        // 13, 15 and 17 pt where the system's text is 13.
        #expect(NoteTextSize.allCases.map { ($0.scale * 13).rounded() } == [13, 15, 17])
    }

    @Test func linkedNotesInThePDFDefaultToTitlesAndAreStored() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.pdfLinkedNotes == .titles)
        store.pdfLinkedNotes = .full
        #expect(temp.defaults.string(forKey: "settings.pdf.linkedNotes") == "full")
        #expect(SettingsStore(defaults: temp.defaults).pdfLinkedNotes == .full)
        temp.defaults.set("everything", forKey: "settings.pdf.linkedNotes")
        #expect(SettingsStore(defaults: temp.defaults).pdfLinkedNotes == .titles)
    }

    @Test func agentSettingsAreEmptyUntilWrittenAndAreStored() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.agentServerAddress == "")
        #expect(store.agentModel == "")

        store.agentServerAddress = "https://server.example"
        store.agentModel = "sample-model"
        #expect(temp.defaults.string(forKey: "settings.agent.serverAddress") == "https://server.example")
        #expect(temp.defaults.string(forKey: "settings.agent.model") == "sample-model")

        let reopened = SettingsStore(defaults: temp.defaults)
        #expect(reopened.agentServerAddress == "https://server.example")
        #expect(reopened.agentModel == "sample-model")

        temp.defaults.set(42, forKey: "settings.agent.serverAddress")
        temp.defaults.set(["a"], forKey: "settings.agent.model")
        let unreadable = SettingsStore(defaults: temp.defaults)
        #expect(unreadable.agentServerAddress == "")
        #expect(unreadable.agentModel == "")
    }

    @Test func modelChecksAreStoredAsText() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.agentModelChecks == "")
        store.agentModelChecks = #"{"x":1}"#
        #expect(temp.defaults.string(forKey: "settings.agent.modelChecks") == #"{"x":1}"#)
        #expect(SettingsStore(defaults: temp.defaults).agentModelChecks == #"{"x":1}"#)
    }

    @Test func languageCodes() {
        #expect(AppLanguage.system.languageCode == nil)
        #expect(AppLanguage.azerbaijani.languageCode == "az")
        #expect(AppLanguage.english.languageCode == "en")
    }
}

/// Plan 011, step 6: the agent's memory and chat settings.
extension SettingsStoreTests {
    @Test func agentMemoryAndChatRetention() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.agentMemoryEnabled)
        #expect(store.chatRetention == .week)
        store.agentMemoryEnabled = false
        store.chatRetention = .off
        #expect(temp.defaults.object(forKey: "settings.agent.memoryEnabled") as? Bool == false)
        #expect(temp.defaults.string(forKey: "settings.agent.chatRetention") == "off")
        let reopened = SettingsStore(defaults: temp.defaults)
        #expect(!reopened.agentMemoryEnabled)
        #expect(reopened.chatRetention == .off)
    }

    /// Plan 021: the agent's instructions are kept, and cut at the limit.
    @Test func agentInstructionsAreKeptAndLimited() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.agentInstructions == "")
        store.agentInstructions = "Task başlıqlarını qısa yaz."
        #expect(SettingsStore(defaults: temp.defaults).agentInstructions == "Task başlıqlarını qısa yaz.")
        store.agentInstructions = String(repeating: "ə", count: SettingsStore.agentInstructionsLimit + 50)
        #expect(store.agentInstructions.count == SettingsStore.agentInstructionsLimit)
        #expect(SettingsStore(defaults: temp.defaults).agentInstructions.count == SettingsStore.agentInstructionsLimit)
    }
}
