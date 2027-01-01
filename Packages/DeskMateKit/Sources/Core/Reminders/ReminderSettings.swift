import Foundation

/// How long before a timed deadline its reminder comes (Q6).
public enum ReminderLead: String, CaseIterable, Identifiable, Sendable {
    case atTime
    case minutes5
    case minutes15
    case minutes30
    case hour1

    public var id: String { rawValue }

    public var minutes: Int {
        switch self {
        case .atTime: 0
        case .minutes5: 5
        case .minutes15: 15
        case .minutes30: 30
        case .hour1: 60
        }
    }
}

/// The reminder settings (Q10, T12), as the planner needs them.
public struct ReminderSettings: Hashable, Sendable {
    public var isEnabled: Bool
    public var lead: ReminderLead
    /// When deadlines without a time are reminded of, on their day.
    public var untimedTime: TimeOfDay

    public init(isEnabled: Bool = true, lead: ReminderLead = .atTime, untimedTime: TimeOfDay = Self.defaultUntimedTime) {
        self.isEnabled = isEnabled
        self.lead = lead
        self.untimedTime = untimedTime
    }

    public static let defaultUntimedTime = TimeOfDay(hour: 9)!
}

/// A time of day is stored as `"HH:mm"` in settings too.
extension TimeOfDay: RawRepresentable {
    public init?(rawValue: String) {
        self.init(storageString: rawValue)
    }

    public var rawValue: String { storageString }
}
