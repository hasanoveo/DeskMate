import AppKit
import Observation

/// Whether the agent panel is open, and where the keyboard goes when it opens and closes
/// (plan 009, Q6). The panel starts closed on every launch (T11).
@MainActor
@Observable
final class AgentPanelModel {
    private(set) var isPresented = false
    /// Changes when the message field should take the keyboard.
    private(set) var focusRequest = 0
    /// A question to send as soon as the panel can (⌘K "Ask the Agent", T13).
    var pendingQuestion: String?

    /// Where the keyboard was before the panel took it: it goes back there.
    @ObservationIgnored private weak var previousWindow: NSWindow?
    @ObservationIgnored private weak var previousResponder: NSResponder?

    func toggle() {
        if isPresented { dismiss() } else { present() }
    }

    /// Opens the panel (or keeps it open) and puts the keyboard in the message field.
    func present() {
        rememberFocus()
        isPresented = true
        focusRequest += 1
    }

    /// Opens the panel and asks `question` there.
    func ask(_ question: String) {
        present()
        pendingQuestion = question
    }

    func dismiss() {
        guard isPresented else { return }
        isPresented = false
        returnFocus()
    }

    /// The keyboard goes back to where it was before the panel took it; the panel stays open.
    func returnFocus() {
        guard let window = previousWindow, let responder = previousResponder else { return }
        DispatchQueue.main.async { window.makeFirstResponder(responder) }
    }

    private func rememberFocus() {
        // Already open: the keyboard may be in the panel; what was before it stays remembered.
        guard !isPresented, let window = NSApp.keyWindow, let responder = window.firstResponder else { return }
        previousWindow = window
        previousResponder = responder
    }
}
