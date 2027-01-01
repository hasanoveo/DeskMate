import AppKit
import SwiftUI

/// Semantic colors (DESIGN.md §4, §9). All are system colors, so light and
/// dark mode and the user's accent color are handled by macOS.
/// Status colors carry meaning only — never decoration.
public enum Palette {
    // Text
    public static let textPrimary = Color.primary
    public static let textSecondary = Color.secondary
    public static let textTertiary = Color(nsColor: .tertiaryLabelColor)

    // Surfaces
    public static let windowBackground = Color(nsColor: .windowBackgroundColor)
    public static let contentBackground = Color(nsColor: .textBackgroundColor)
    public static let separator = Color(nsColor: .separatorColor)
    /// A quiet surface behind a small block of text (the user's question in the agent panel).
    public static let quietFill = Color(nsColor: .quaternarySystemFill)

    /// Behind a list row while the pointer is over it (plan 012, T10).
    public static let rowHover = Color(nsColor: .quaternarySystemFill)
    /// Behind a sidebar row while something dragged is over it and would be dropped there
    /// (plan 012, T14): the accent, faint, like a drop target in Finder.
    public static let dropTarget = Color.accentColor.opacity(0.2)

    // Accent: the user's system accent color.
    public static let accent = Color.accentColor

    // Keyboard highlight in a short list (picker popovers): the system selection colors.
    public static let highlight = Color(nsColor: .selectedContentBackgroundColor)
    public static let textOnHighlight = Color(nsColor: .alternateSelectedControlTextColor)

    // Status
    public static let statusOverdue = Color(nsColor: .systemRed)
    public static let statusToday = Color.accentColor
    public static let statusDone = Color.secondary
}
