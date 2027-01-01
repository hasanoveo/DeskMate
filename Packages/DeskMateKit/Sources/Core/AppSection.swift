/// Top-level sections of the main window, in sidebar order.
public enum AppSection: String, CaseIterable, Identifiable, Sendable {
    case today
    case upcoming
    case all
    case completed
    case notes
    /// The links between notes and tasks as a map (plan 023).
    case graph

    public var id: String { rawValue }

    /// The task view this section shows; `nil` for Notes and the Graph.
    public var taskView: TaskView? {
        switch self {
        case .today: .today
        case .upcoming: .upcoming
        case .all: .all
        case .completed: .completed
        case .notes, .graph: nil
        }
    }
}
