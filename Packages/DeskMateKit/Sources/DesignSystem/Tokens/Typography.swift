import AppKit
import SwiftUI

/// Type tiers (DESIGN.md §9): system font, four tiers.
/// Built on text styles so the system text size settings still apply.
public enum Typography {
    /// Screen and detail titles.
    public static let title: Font = .title2.weight(.semibold)
    /// Main content: list rows, notes.
    public static let body: Font = .body
    /// Supporting text: empty-state lines, setting explanations.
    public static let secondary: Font = .subheadline
    /// Small metadata: dates, counters.
    public static let small: Font = .caption

    /// Fonts of the Markdown editor (DESIGN.md §4). The editor is an AppKit text view, so
    /// these are `NSFont`s; they follow the same system text styles as the tiers above.
    @MainActor
    public enum Editor {
        /// How many times the system's text size the editors' text is (plan 018): the user's
        /// "Text size" setting. Text that is only shown in the editor's style keeps 1.
        public static var scale: CGFloat = 1

        /// Running text: the same size as `Typography.body`, times `scale`.
        public static var body: NSFont { body(scale: scale) }

        public static func body(scale: CGFloat) -> NSFont {
            let font = NSFont.preferredFont(forTextStyle: .body)
            return scale == 1 ? font : .systemFont(ofSize: size(font.pointSize, scale))
        }

        /// A heading line. Level 1 is as large as `Typography.title`; deeper levels step
        /// down, and levels below 3 look like level 3.
        public static func heading(_ level: Int) -> NSFont { heading(level, scale: scale) }

        public static func heading(_ level: Int, scale: CGFloat) -> NSFont {
            let style: NSFont.TextStyle = switch level {
            case ...1: .title2
            case 2: .title3
            default: .headline
            }
            return .systemFont(ofSize: size(NSFont.preferredFont(forTextStyle: style).pointSize, scale), weight: .semibold)
        }

        /// Inline code and code blocks: monospaced, at the size of the running text.
        public static var code: NSFont { code(scale: scale) }

        public static func code(scale: CGFloat) -> NSFont {
            .monospacedSystemFont(ofSize: size(NSFont.preferredFont(forTextStyle: .body).pointSize, scale), weight: .regular)
        }

        /// A whole number of points: 13 pt at 15/13 is 15 pt.
        private static func size(_ points: CGFloat, _ scale: CGFloat) -> CGFloat {
            scale == 1 ? points : (points * scale).rounded()
        }
    }
}
