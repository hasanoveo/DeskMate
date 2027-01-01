import AppKit
import LocalAuthentication
import Observation

/// Whether locked notes may be shown (plan 015, step 2). All locked notes open together with one
/// Touch ID or Mac password check, and close together when the Mac locks or sleeps and when the
/// app quits (the state lives only in memory). A gate, not encryption: the text is stored as it is.
@MainActor
@Observable
final class NoteLock {
    /// Whether locked notes are open now.
    private(set) var isOpen = false

    /// The check that is under way, so a second request waits for it instead of asking again.
    @ObservationIgnored private var pending: Task<Bool, Never>?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let closing: [(NotificationCenter, Notification.Name)] = [
            (workspace, NSWorkspace.willSleepNotification),
            (workspace, NSWorkspace.screensDidSleepNotification),
            (workspace, NSWorkspace.sessionDidResignActiveNotification),
            (distributed, Notification.Name("com.apple.screenIsLocked")),
        ]
        for (center, name) in closing {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
            observers.append((center, token))
        }
    }

    /// Whether this Mac can check its owner — it has a login password (Touch ID is optional).
    /// Without it nothing can be locked.
    var isAvailable: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    /// Opens locked notes: asks for Touch ID or the Mac password unless they are open already.
    /// Returns whether they are open. A cancelled or failed check changes nothing.
    @discardableResult
    func open() async -> Bool {
        if isOpen { return true }
        if let pending { return await pending.value }
        let reason = String(localized: "open locked notes")
        let check = Task { @MainActor in
            do {
                return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            } catch {
                return false
            }
        }
        pending = check
        let opened = await check.value
        pending = nil
        if opened { isOpen = true }
        return opened
    }

    /// Closes locked notes again.
    func close() {
        isOpen = false
    }

    /// Whether this note's text may be shown now.
    func mayShow(locked: Bool) -> Bool {
        !locked || isOpen
    }
}
