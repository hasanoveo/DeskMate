import Foundation
import Observation

/// One round of "edit this text with AI": an action is chosen, the answer streams in as a proposal,
/// and the user accepts it, tries again or cancels. Nothing here touches the user's text — the
/// proposal is only offered; applying it is the caller's step.
@MainActor
@Observable
public final class TextEditRun {
    public enum Phase: Equatable, Sendable {
        /// Waiting for the user to pick an action.
        case choosing
        /// The answer is arriving; `text` is what there is to show so far.
        case running(action: TextEditAction, text: String)
        /// The answer is complete and cleaned: this is what would replace the text.
        case ready(action: TextEditAction, proposal: String)
        case failed(action: TextEditAction, error: AIError)
    }

    public private(set) var phase: Phase = .choosing {
        didSet { onPhaseChange?(phase) }
    }

    @ObservationIgnored private let makeProvider: @MainActor () throws(AIError) -> any AIProvider
    @ObservationIgnored private var task: Task<Void, Never>?
    /// What the last action was asked about, for trying again.
    @ObservationIgnored private var last: (action: TextEditAction, text: String)?
    /// Grows with every start and cancel, so a stream that was left behind cannot change the phase.
    @ObservationIgnored private var generation = 0
    /// For tests: every phase, in order.
    @ObservationIgnored var onPhaseChange: ((Phase) -> Void)?

    /// - Parameter provider: asked at each start, so the settings of that moment are used.
    public init(provider: @escaping @MainActor () throws(AIError) -> any AIProvider) {
        makeProvider = provider
    }

    /// Asks the model to apply `action` to `text`. A run already in progress is stopped first.
    public func start(_ action: TextEditAction, on text: String) {
        stop()
        last = (action, text)
        let provider: any AIProvider
        do {
            provider = try makeProvider()
        } catch {
            phase = .failed(action: action, error: error)
            return
        }
        let generation = generation
        phase = .running(action: action, text: "")
        let request = TextEditPrompt.request(for: action, text: text)
        task = Task { [weak self] in
            var raw = ""
            do {
                for try await case .text(let piece) in provider.stream(request) {
                    raw += piece
                    guard let self, self.generation == generation else { return }
                    self.phase = .running(action: action, text: TextEditOutput.preview(raw))
                }
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                self.phase = .ready(
                    action: action,
                    proposal: try TextEditOutput.proposal(from: raw, replacing: text, action: action)
                )
            } catch {
                guard let self, self.generation == generation, !(error is CancellationError) else { return }
                self.phase = .failed(action: action, error: AIError(error))
            }
        }
    }

    /// The same action on the same text once more; the earlier proposal is dropped.
    public func retry() {
        guard let last else { return }
        start(last.action, on: last.text)
    }

    /// Stops a running request at once and goes back to choosing. The user's text was never touched.
    public func cancel() {
        stop()
        phase = .choosing
    }

    private func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }

    /// Waits until the current request has ended. For tests.
    func settle() async {
        await task?.value
    }
}
