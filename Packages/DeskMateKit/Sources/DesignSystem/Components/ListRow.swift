import AppKit
import SwiftUI

/// Row template for content lists (tasks, notes): one row, one item (DESIGN.md §3, §4).
///
/// First line: optional leading mark · title · optional accessory on the right (a note's
/// date). Second line, under the title: optional details in the secondary style (a task's
/// deadline, project and counts; a note's preview and project). Without details the row
/// has one line. Missing parts take no space (DESIGN.md §1.3).
public struct ListRow<Leading: View, Accessory: View, Details: View>: View {
    private let title: Text
    private let leading: Leading
    private let accessory: Accessory
    private let details: Details?

    public init(
        title: Text,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder accessory: () -> Accessory,
        details: Details?
    ) {
        self.title = title
        self.leading = leading()
        self.accessory = accessory()
        self.details = details
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            leading
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    title
                        .font(Typography.body)
                        .foregroundStyle(Palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.s)
                    // Metadata keeps its one line; the title gives way and truncates instead.
                    accessory
                        .font(Typography.small)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                if let details {
                    details
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

public extension View {
    /// Rows of this list are at least as tall as a row with a second line (plan 020). A macOS list
    /// gives a row it inserts while on screen the height of one line and keeps it (T11): rows
    /// that always have two lines (notes) need their height before they are drawn.
    func listRowsHaveTwoLines() -> some View {
        environment(\.defaultMinListRowHeight, ListRowMetrics.twoLineHeight)
    }
}

/// The height `ListRow` takes, from the fonts of its tiers.
@MainActor
public enum ListRowMetrics {
    /// A row with a title and a second line: both lines, the space between them, the row's
    /// padding and the list's own space above and below a row (`Spacing.xs` each, measured).
    /// Rounding up only makes every row a little taller alike; less would leave inserted rows
    /// shorter than the others.
    public static var twoLineHeight: CGFloat {
        lineHeight(.body) + Spacing.xs + lineHeight(.subheadline) + 2 * Spacing.xs + 2 * Spacing.xs
    }

    private static func lineHeight(_ style: NSFont.TextStyle) -> CGFloat {
        let font = NSFont.preferredFont(forTextStyle: style)
        return (font.ascender - font.descender + font.leading).rounded(.up)
    }
}

public extension ListRow where Accessory == EmptyView {
    init(title: Text, @ViewBuilder leading: () -> Leading, details: Details?) {
        self.init(title: title, leading: leading, accessory: { EmptyView() }, details: details)
    }
}

public extension ListRow where Leading == EmptyView {
    init(title: Text, @ViewBuilder accessory: () -> Accessory, details: Details?) {
        self.init(title: title, leading: { EmptyView() }, accessory: accessory, details: details)
    }
}

/// The parts of a row's second line, left to right with space between them. The others keep
/// their width; the one marked `listRowDetailShortenable()` takes what is left and is cut short,
/// or is left out when less than `Layout.List.detailMinWidth` is left.
public struct ListRowDetails<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        ListRowDetailsLayout {
            content
        }
        .clipped()
    }
}

public extension View {
    /// Marks the one part of a row's second line that may be cut short or left out.
    func listRowDetailShortenable() -> some View {
        layoutValue(key: ShortenableDetail.self, value: true)
    }
}

private struct ShortenableDetail: LayoutValueKey {
    static let defaultValue = false
}

/// Lays out `ListRowDetails`.
struct ListRowDetailsLayout: SwiftUI.Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let natural = sizes.reduce(0) { $0 + $1.width } + Spacing.m * CGFloat(max(0, subviews.count - 1))
        return CGSize(width: min(proposal.width ?? natural, natural), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let fixed = zip(subviews, sizes).filter { !$0.0[ShortenableDetail.self] }.reduce(0) { $0 + $1.1.width }
        let gaps = Spacing.m * CGFloat(max(0, subviews.count - 1))
        let left = bounds.width - fixed - gaps
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes) {
            var width = size.width
            if subview[ShortenableDetail.self] {
                guard left >= Layout.List.detailMinWidth else {
                    // Left out: placed outside the line, which is clipped.
                    subview.place(at: CGPoint(x: bounds.maxX + Spacing.xxl, y: bounds.minY), proposal: .zero)
                    continue
                }
                width = min(size.width, left)
            }
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + Spacing.m
        }
    }
}

/// Two parts on one line: the first takes what is left; the second keeps its own width but
/// at most half the line, and is cut short beyond that (a note's preview and project, A5).
public struct ListRowSplit: SwiftUI.Layout {
    public init() {}

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width } + Spacing.m
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        guard subviews.count > 1, let second = subviews.last else {
            first.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
            return
        }
        let secondWidth = min(second.sizeThatFits(.unspecified).width, bounds.width / 2)
        let firstWidth = max(0, bounds.width - secondWidth - Spacing.m)
        first.place(at: bounds.origin, proposal: ProposedViewSize(width: firstWidth, height: bounds.height))
        second.place(
            at: CGPoint(x: bounds.maxX - secondWidth, y: bounds.minY),
            proposal: ProposedViewSize(width: secondWidth, height: bounds.height)
        )
    }
}

/// A quiet rounded background while the pointer is over a list row (plan 012, T10). It is
/// inset like the system's selection and stays off a selected row, which has its own.
public struct ListRowHover: ViewModifier {
    let isSelected: Bool
    @State private var isHovering = false

    public func body(content: Content) -> some View {
        content
            .onHover { isHovering = $0 }
            .listRowBackground(
                RoundedRectangle(cornerRadius: Radius.medium)
                    .fill(isHovering && !isSelected ? Palette.rowHover : Color.clear)
                    .padding(.horizontal, Layout.List.rowInset)
            )
    }
}

public extension View {
    /// Shows `Palette.rowHover` behind a list row while the pointer is over it.
    func listRowHover(isSelected: Bool) -> some View {
        modifier(ListRowHover(isSelected: isSelected))
    }
}

#Preview("List rows — light") {
    ListRowPreview()
        .preferredColorScheme(.light)
}

#Preview("List rows — dark") {
    ListRowPreview()
        .preferredColorScheme(.dark)
}

private struct ListRowPreview: View {
    var body: some View {
        List {
            ListRow(title: Text(verbatim: "Sample task"), leading: {
                Image(systemName: "circle").foregroundStyle(Palette.textTertiary)
            }, details: ListRowDetails {
                Text(verbatim: "tomorrow")
                Label { Text(verbatim: "Sample project") } icon: { Image(systemName: "folder") }
            })
            ListRow(title: Text(verbatim: "Task without values"), leading: {
                Image(systemName: "circle").foregroundStyle(Palette.textTertiary)
            }, details: Optional<EmptyView>.none)
            ListRow(
                title: Text(verbatim: "Sample note"),
                accessory: { Text(verbatim: "Nov 26") },
                details: ListRowDetails { Text(verbatim: "First line of the note as a preview") }
            )
        }
    }
}
