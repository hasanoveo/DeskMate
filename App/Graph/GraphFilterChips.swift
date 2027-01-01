import Core
import DesignSystem
import SwiftUI

/// What the graph is narrowed to, over its top left corner (plan 031, B4): one chip per chosen
/// project, tag and person — symbol, name, × — and "Clear" at the end. They float over the graph
/// and wrap onto the next line in a narrow window.
struct GraphFilterChips: View {
    let filter: GraphFilter
    let library: TaskLibrary
    let onChange: (GraphFilter) -> Void

    @Environment(\.locale) private var locale

    private struct Chip: Identifiable {
        let id: UUID
        let name: String
        let symbol: String
    }

    /// Projects, then tags, each in the sidebar's order, then people alphabetically.
    private var chips: [Chip] {
        library.sortedProjects(locale: locale).filter { filter.projects.contains($0.id) }
            .map { Chip(id: $0.id, name: $0.name, symbol: "folder") }
            + library.sortedTags(locale: locale).filter { filter.tags.contains($0.id) }
            .map { Chip(id: $0.id, name: $0.name, symbol: "tag") }
            + library.sortedPeople(locale: locale).filter { filter.people.contains($0.id) }
            .map { Chip(id: $0.id, name: $0.name, symbol: "person") }
    }

    var body: some View {
        ChipFlow(spacing: Spacing.xs) {
            ForEach(chips) { chip in
                chipView(chip)
            }
            Button("Clear") { onChange(.all) }
                .buttonStyle(.plain)
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
        }
    }

    private func chipView(_ chip: Chip) -> some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: chip.symbol)
                .foregroundStyle(Palette.textSecondary)
            Text(verbatim: chip.name)
                .lineLimit(1)
            Button {
                remove(chip.id)
            } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(Palette.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .font(Typography.small)
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .background(Palette.quietFill, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Filter: \(chip.name)"))
        .accessibilityAction(named: Text("Remove")) { remove(chip.id) }
    }

    private func remove(_ id: UUID) {
        var filter = filter
        filter.toggle(id, in: library)
        onChange(filter)
    }
}

/// Lays its views out left to right, starting a new line where the next one does not fit.
private struct ChipFlow: SwiftUI.Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(in: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(in: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(in maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if !row.indices.isEmpty, width > maxWidth {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
