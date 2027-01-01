import CoreGraphics

/// The measures of a task's PDF, in points: one place for every size, distance and color
/// on the page (plan 006, T3). Paper is not the interface — these are not the screen's
/// design tokens — but they follow the same 4 pt scale. Colors are fixed: paper is white
/// whatever the appearance of the Mac is.
public struct PDFStyle: Sendable {
    /// Empty edge around the page content.
    public var margin: CGFloat = 56
    /// Width of the logo mark in the top strip; never below 20 pt (DESIGN.md §9).
    public var logoWidth: CGFloat = 28
    /// From the top strip (logo and date) down to the title.
    public var headerGap: CGFloat = 32
    /// Baseline of the page number, measured from the bottom edge of the page.
    public var footerBaseline: CGFloat = 28

    public var titleSize: CGFloat = 20
    public var bodySize: CGFloat = 11
    /// Section headings ("Subtasks"), the date and the page number.
    public var smallSize: CGFloat = 9
    /// Headings inside notes, levels 1–3.
    public var headingSizes: [CGFloat] = [15, 13, 11]
    /// The title of a linked note shown in full.
    public var noteTitleSize: CGFloat = 12
    public var codeSize: CGFloat = 10
    /// Extra distance between the lines of a paragraph.
    public var lineSpacing: CGFloat = 3

    /// Between the lines of one group: properties, list items, checklist steps.
    public var tightSpacing: CGFloat = 4
    /// Between paragraphs.
    public var paragraphSpacing: CGFloat = 8
    /// Before a heading inside notes.
    public var headingSpacing: CGFloat = 16
    /// Before a section: the notes, the checklist, the linked notes.
    public var sectionSpacing: CGFloat = 24
    /// Between a property's label column and its value; between a list mark and its text.
    public var columnGap: CGFloat = 16
    public var listMarkWidth: CGFloat = 16
    /// How much deeper each level of a nested list starts.
    public var listIndent: CGFloat = 16
    /// Width of the bar beside a quote, and the quote's indent.
    public var quoteBarWidth: CGFloat = 2
    public var quoteIndent: CGFloat = 12
    public var ruleWidth: CGFloat = 0.5

    /// Between an image and the text above and below it.
    public var imageSpacing: CGFloat = 12
    /// The tallest an image is drawn, as a share of the page's text area (plan 018): it always
    /// fits a page, with room left for the text around it.
    public var imageMaxHeightShare: CGFloat = 0.5
    /// The most pixels an image keeps on its longest side in the file; a larger one is made smaller.
    public var imageMaxPixels = 1600
    /// How a photo is compressed in the file (JPEG quality, 0…1).
    public var imageQuality: CGFloat = 0.85

    /// The marks of an open and a done step. Both are in the system font itself: a mark
    /// borrowed from another font ("☐") shifts its line by that font's measures.
    public var openBox = "□"
    public var doneBox = "☑"

    /// Gray levels, 0 (black) … 1 (white).
    public var textGray: CGFloat = 0.1
    public var secondaryGray: CGFloat = 0.45
    public var ruleGray: CGFloat = 0.8

    public init() {}

    func headingSize(level: Int) -> CGFloat {
        headingSizes[min(max(level, 1), headingSizes.count) - 1]
    }
}
