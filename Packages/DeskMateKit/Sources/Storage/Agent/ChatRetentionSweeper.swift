import Core
import Foundation
import os

/// Deletes the conversations whose time is up (plan 011, Q6): at launch, every hour while the app
/// runs, and at once when the retention changes. With `off`, every saved conversation goes.
@MainActor
public final class ChatRetentionSweeper {
    public static let interval: Duration = .seconds(3600)
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "agent")

    private let store: ChatHistoryStore
    private let retention: @MainActor () -> ChatRetention
    private let now: @MainActor () -> Date
    private var timer: Task<Void, Never>?

    public init(
        store: ChatHistoryStore,
        retention: @escaping @MainActor () -> ChatRetention,
        now: @escaping @MainActor () -> Date = { .now }
    ) {
        self.store = store
        self.retention = retention
        self.now = now
    }

    /// Deletes what is past the retention now. Returns how many conversations went.
    @discardableResult
    public func sweep() -> Int {
        let deleted = (try? store.deleteChats(lastChangedBefore: retention().cutoff(now: now()))) ?? 0
        if deleted > 0 { Self.logger.info("Deleted \(deleted, privacy: .public) expired chats") }
        return deleted
    }

    /// Sweeps now and then every `interval`, until `stop()`.
    public func start(every interval: Duration = ChatRetentionSweeper.interval) {
        sweep()
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                self?.sweep()
            }
        }
    }

    public func stop() {
        timer?.cancel()
        timer = nil
    }
}
