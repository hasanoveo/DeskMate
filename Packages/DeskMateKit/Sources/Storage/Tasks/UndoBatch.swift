import Core
import Foundation

/// Collects the undo steps of several `TaskEditor` actions and registers them as one step
/// (plan 010, T3): everything the agent changes in one answer goes back with one ⌘Z.
///
/// The actions are written at once — pass `recorder` as their undo manager — but nothing reaches
/// the window's undo manager until `register(on:actionName:)`. Meanwhile the user's own actions
/// keep their own steps, since they go to the window's undo manager directly.
@MainActor
public final class UndoBatch {
    /// Pass this to `TaskEditor` instead of the window's undo manager.
    public var recorder: UndoManager { recording }
    private let recording = RecordingUndoManager()
    private var isOpen = true
    /// Called after the step is undone (`true`) or redone (`false`).
    private var onChange: ((_ undone: Bool) -> Void)?

    public init() {
        recording.groupsByEvent = false
        recording.beginUndoGrouping()
    }

    /// Whether any action was recorded. (An empty undo group still counts as undoable, so the
    /// registrations are counted.)
    public var isEmpty: Bool {
        closeIfOpen()
        return recording.registrations == 0
    }

    /// Registers everything recorded as one step on `undoManager`, named `actionName`. Does
    /// nothing when nothing was recorded. Call once, after the last action.
    public func register(on undoManager: UndoManager?, actionName: String, onChange: ((_ undone: Bool) -> Void)? = nil) {
        guard !isEmpty, let undoManager else { return }
        self.onChange = onChange
        registerUndo(on: undoManager, actionName: actionName)
    }

    private func closeIfOpen() {
        guard isOpen else { return }
        isOpen = false
        recorder.endUndoGrouping()
    }

    private func registerUndo(on undoManager: UndoManager, actionName: String) {
        // The undo manager does not keep its target: the step keeps the batch itself, since nothing
        // else does once the answer is over.
        undoManager.registerUndo(withTarget: self) { [self] _ in
            MainActor.assumeIsolated {
                // The recorded group writes the inverse lists and records their own inverses as
                // its redo group.
                recorder.undo()
                registerRedo(on: undoManager, actionName: actionName)
                onChange?(true)
            }
        }
        undoManager.setActionName(actionName)
    }

    private func registerRedo(on undoManager: UndoManager, actionName: String) {
        undoManager.registerUndo(withTarget: self) { [self] _ in
            MainActor.assumeIsolated {
                recorder.redo()
                registerUndo(on: undoManager, actionName: actionName)
                onChange?(false)
            }
        }
        undoManager.setActionName(actionName)
    }
}

/// An undo manager that counts what is registered with it.
@MainActor
private final class RecordingUndoManager: UndoManager {
    private(set) var registrations = 0

    // `registerUndo(withTarget:handler:)`, which `TaskEditor` uses, ends here.
    override func __registerUndoWithTarget(_ target: Any, handler: @escaping @MainActor (Any) -> Void) {
        registrations += 1
        super.__registerUndoWithTarget(target, handler: handler)
    }
}
