import SwiftUI

/// Animation durations (DESIGN.md §1.9): short and functional.
public enum Motion {
    /// Hover, selection, small state changes.
    public static let fast: TimeInterval = 0.15
    /// Showing or hiding a panel or row.
    public static let standard: TimeInterval = 0.25

    /// All durations, shortest first.
    public static let scale: [TimeInterval] = [fast, standard]

    /// Longest allowed duration; nothing in the app animates longer.
    public static let maximum: TimeInterval = 0.3

    /// Animation for the given duration, or none when Reduce Motion is on.
    public static func animation(_ duration: TimeInterval, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: duration)
    }
}
