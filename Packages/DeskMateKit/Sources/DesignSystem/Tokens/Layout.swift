import CoreGraphics

/// Window and column sizes for the three-column main window (DESIGN.md §2).
public enum Layout {
    public enum Sidebar {
        public static let minWidth: CGFloat = 180
        public static let idealWidth: CGFloat = 200
        public static let maxWidth: CGFloat = 280
    }

    public enum List {
        public static let minWidth: CGFloat = 260
        public static let idealWidth: CGFloat = 320
        public static let maxWidth: CGFloat = 480
        /// How far the system's selection is inset from a list's edges; a row's own
        /// background (hover, drop target) follows it (plan 012, T10).
        public static let rowInset: CGFloat = 10
        /// The narrowest a row's shortenable detail (a task's project name) is shown; with
        /// less room it is left out rather than cut to a letter or two.
        public static let detailMinWidth: CGFloat = 64
    }

    public enum Detail {
        public static let minWidth: CGFloat = 320
        /// A long checklist scrolls instead of pushing the notes and properties away.
        public static let subtasksMaxHeight: CGFloat = 200
        /// A long list of links scrolls instead of pushing the text and properties away.
        public static let linksMaxHeight: CGFloat = 132
    }

    public enum Window {
        /// Size on first launch; later launches restore the user's size.
        public static let defaultWidth: CGFloat = 1040
        public static let defaultHeight: CGFloat = 640
        public static let minHeight: CGFloat = 400
    }

    /// The project and tag picker popovers.
    public enum Picker {
        public static let width: CGFloat = 260
        /// Taller lists scroll.
        public static let maxListHeight: CGFloat = 240
    }

    /// The ⌘K command palette (Plan 004).
    public enum Palette {
        /// Widest the panel gets; in a narrow window it fits the window with a margin.
        public static let width: CGFloat = 560
        /// Distance from the top of the window content.
        public static let topInset: CGFloat = 48
        /// Taller result lists scroll.
        public static let maxListHeight: CGFloat = 360
    }

    /// The Markdown editor's live preview (Plan 013): what it draws instead of hidden marks.
    public enum Editor {
        /// Space a quote's text keeps from the left edge, for the bar.
        public static let quoteIndent: CGFloat = 14
        /// Width of the bar beside a quote.
        public static let quoteBarWidth: CGFloat = 3
        /// How far the bar is from the left edge of the text.
        public static let quoteBarInset: CGFloat = 2
        /// Thickness of a rule ("---") and of strikethrough in print.
        public static let ruleWidth: CGFloat = 1
        /// A checkbox's side as a share of the line's text height.
        public static let checkboxScale: CGFloat = 0.85
        /// The tallest an image in a note is shown (plan 016); it is never drawn larger than it is.
        public static let imageMaxHeight: CGFloat = 360
        /// Height of a link's preview card, and the side of its picture.
        public static let cardHeight: CGFloat = 64
        /// Space around an image or a card inside its line.
        public static let embedPadding: CGFloat = 4
        /// How far the pointer may move while a link or a card is clicked; further, it is a drag
        /// that selects text (plan 020).
        public static let clickSlop: CGFloat = 4
        /// Width of the accent-colored ring around a selected image (plan 020); it is drawn in
        /// the image's `embedPadding`.
        public static let imageSelectionWidth: CGFloat = 3
        /// Thickness of a card's border.
        public static let cardBorderWidth: CGFloat = 1
        /// The widest a note's text column gets, in ems of its running text (plan 018): about 75
        /// characters to a line, whatever the text size. A wider pane leaves the rest empty.
        public static let measure: CGFloat = 38
        /// Extra room between lines, as a share of a line's own height (plan 018): the lines of
        /// running text end up about 1.45 times the text size apart.
        public static let lineSpacing: CGFloat = 0.2
        /// Extra room above a heading line (not above the first line of a text).
        public static let headingSpacing: CGFloat = 8
    }

    /// The "Edit with AI" popover (Plan 008).
    public enum AIEdit {
        public static let width: CGFloat = 340
        /// A longer proposal scrolls.
        public static let maxProposalHeight: CGFloat = 220
    }

    /// The agent panel (Plan 009): a column on the right of the content area.
    public enum Agent {
        /// The panel's width beside the list (and the detail).
        public static let width: CGFloat = 340
        /// The message field grows to this many lines, then scrolls (lines follow the text size).
        public static let inputMaxLines = 6
        /// Widest a question of the user gets; answers take the whole width.
        public static let questionMaxWidth: CGFloat = 260
        /// The list of saved chats (plan 011): its width, and its height before it scrolls.
        public static let chatsWidth: CGFloat = 300
        public static let chatsMaxHeight: CGFloat = 320
        /// Height of one saved chat in that list.
        public static let chatRowHeight: CGFloat = 37
    }

    public enum Settings {
        /// Width of the Settings window content.
        public static let width: CGFloat = 480
        /// Tallest the agent's memory list gets before it scrolls (plan 011): eight entries, so the
        /// Memory pane stays on a small screen.
        public static let memoryListMaxHeight: CGFloat = 296
        /// Height of one entry in that list: its text on one line and a small line under it.
        public static let memoryRowHeight: CGFloat = 37
        /// The agent's instructions field (plan 021): about four lines empty, growing to about eight
        /// before it scrolls.
        public static let instructionsMinHeight: CGFloat = 72
        public static let instructionsMaxHeight: CGFloat = 144
    }

    /// The "About" window (Plan 007).
    /// The graph of links (plan 023).
    public enum Graph {
        /// Radius of a node with one link, and of the most linked ones.
        public static let nodeMin: CGFloat = 4.5
        public static let nodeMax: CGFloat = 11
        /// How far around a node a click or the pointer still counts as on it.
        public static let hitSlop: CGFloat = 6
        public static let edgeWidth: CGFloat = 1
        /// Width of an open task's ring and of the selected node's outline.
        public static let ringWidth: CGFloat = 1.5
        /// Space between a node and its name.
        public static let labelGap: CGFloat = 4
        /// Longest name shown, in characters; longer ones are cut.
        public static let labelLength = 24
        /// From this zoom on every node shows its name in full strength; below it the names fade,
        /// and under `labelHiddenScale` only the node in focus and its neighbours show theirs.
        public static let labelScale: CGFloat = 0.75
        public static let labelHiddenScale: CGFloat = 0.4
        public static let minScale: CGFloat = 0.15
        public static let maxScale: CGFloat = 2.5
        /// One step of zooming in or out (View menu).
        public static let zoomStep: CGFloat = 1.25
        /// Space kept free around the graph when all of it is fitted into the view.
        public static let fitMargin: CGFloat = 56
        /// How strongly nodes outside the focus are shown.
        public static let dimmedOpacity: Double = 0.22
        /// How strongly the neighbours from outside the filter are shown (plan 028).
        public static let outsideOpacity: Double = 0.45
        /// Radius of a person, tag or project with one member, and of the largest (plan 029).
        public static let centerMin: CGFloat = 8
        public static let centerMax: CGFloat = 14
        /// Width of the line that ties an item to its person, tag or project: thinner than a link.
        public static let membershipWidth: CGFloat = 0.75
        /// How strongly that line is shown, against a link's.
        public static let membershipOpacity: Double = 0.55
    }

    public enum About {
        /// Fixed width of the window content; the height follows the content.
        public static let width: CGFloat = 280
        /// Size of the app icon at the top.
        public static let iconSize: CGFloat = 96
    }

    /// The widgets (plan 032). Their size, background and corners are the system's.
    public enum Widget {
        /// How many task rows each size shows (V13); a longer list ends with "and N more".
        public static let smallRows = 3
        public static let mediumRows = 4
        public static let largeRows = 10
        /// Between the list's name and the first row.
        public static let headerSpacing: CGFloat = Spacing.s
        /// Between rows: rows are separated by space, not lines (DESIGN.md §9).
        public static let rowSpacing: CGFloat = Spacing.xs
        /// Between a row's circle, title and deadline.
        public static let rowItemSpacing: CGFloat = Spacing.s
        /// The completion circle's click area: larger than the circle itself, which alone is a hard
        /// target on the desktop. Its width replaces the spacing after the circle, so rows look the same.
        public static let circleHitWidth: CGFloat = 28
        /// Between a note's title, text and time.
        public static let noteSpacing: CGFloat = Spacing.xs
    }

    /// Narrowest content area (list + detail) that still shows the detail column.
    /// Below this the detail column is hidden and the list takes the whole area.
    public static let detailVisibilityThreshold: CGFloat = List.idealWidth + Detail.minWidth

    /// Narrowest content area that shows the list, the detail and the open agent panel side by side.
    /// Below it the detail is hidden while the panel is open.
    public static let agentBesideDetailThreshold: CGFloat = List.idealWidth + Detail.minWidth + Agent.width

    /// Narrowest content area that shows the list beside the open agent panel. Below it the panel
    /// takes the whole content area.
    public static let agentBesideListThreshold: CGFloat = List.minWidth + Agent.width
}
