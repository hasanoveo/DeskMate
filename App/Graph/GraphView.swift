import AppKit
import Core
import DesignSystem
import SwiftUI

/// The Graph section (plan 023, B): the links between notes and tasks as a map. It takes the
/// whole content area. Without links it is a calm empty state.
struct GraphSectionView: View {
    let store: TaskStore
    let model: GraphModel
    /// Whether the ⌘K palette lies over the graph.
    let isCovered: Bool
    /// Opens a note, task, person, tag or project (a double-click or Return on its node).
    let onOpen: (GraphNodeID) -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        // A project, tag or person that is gone leaves the filter (plan 028).
        let filter = model.filter.pruned(for: store.library)
        let layers = model.layers
        let graph = LinkGraph(library: store.library, filter: filter, layers: layers)
        Group {
            if graph.isEmpty, !filter.isEmpty {
                // A layer that is off would show something (plan 031, B3): say where it is.
                if layers != .all, !LinkGraph(library: store.library, filter: filter, layers: .all).isEmpty {
                    EmptyState(Text("\(Text("No links in this selection"))\n\(Text("Turn on a layer in “Show”"))"))
                } else {
                    EmptyState(Text("No links in this selection"))
                }
            } else if graph.isEmpty {
                EmptyState(Text("\(Text("No links yet"))\n\(Text("Link a note to another note or to a task, and it appears here."))"))
            } else {
                GraphCanvas(model: model, onOpen: onOpen)
            }
        }
        // What the graph is narrowed to (plan 031, B4): over the graph, not pushing it down.
        .overlay(alignment: .topLeading) {
            if !filter.isEmpty {
                GraphFilterChips(filter: filter, library: store.library) { model.setFilter($0) }
                    .padding(Spacing.m)
            }
        }
        .onAppear {
            model.isCovered = isCovered
            model.setFilter(filter)
            model.show(graph, under: filter, layers: layers)
        }
        .onChange(of: graph) { _, new in model.show(new, under: filter, layers: layers) }
        .onChange(of: filter) { _, new in
            model.setFilter(new)
            model.show(graph, under: new, layers: layers)
        }
        .onChange(of: layers) { _, new in model.show(graph, under: filter, layers: new) }
        .onChange(of: isCovered) { _, covered in model.isCovered = covered }
        // No line under the toolbar: the graph is one surface with it, like a list at its top.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

/// The graph itself: drawn on a canvas, moved with the pointer and the keyboard.
private struct GraphCanvas: View {
    let model: GraphModel
    let onOpen: (GraphNodeID) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    /// What the drag under way moves.
    @State private var drag: Drag?
    /// The zoom when a pinch began.
    @State private var pinchScale: CGFloat?
    @State private var lastClick: (id: GraphNodeID, time: TimeInterval)?

    private enum Drag {
        case node(Int, moved: Bool)
        case view(from: CGSize, moved: Bool)
    }

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.resized(to: $0) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.frameInWindow = $0 }
        .onContinuousHover { phase in
            switch phase {
            case let .active(point): model.hover(at: drag == nil ? point : nil)
            case .ended: model.hover(at: nil)
            }
        }
        .pointerStyle(model.hovered == nil ? .default : .link)
        .gesture(dragGesture)
        .gesture(
            MagnifyGesture()
                .onChanged { value in
                    if pinchScale == nil { pinchScale = model.scale }
                    model.zoom(to: (pinchScale ?? 1) * value.magnification, around: value.startLocation)
                }
                .onEnded { _ in pinchScale = nil }
        )
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(.leftArrow) { model.moveSelection(dx: -1, dy: 0); return .handled }
        .onKeyPress(.rightArrow) { model.moveSelection(dx: 1, dy: 0); return .handled }
        .onKeyPress(.upArrow) { model.moveSelection(dx: 0, dy: -1); return .handled }
        .onKeyPress(.downArrow) { model.moveSelection(dx: 0, dy: 1); return .handled }
        .onKeyPress(.return) {
            guard let selected = model.selected else { return .ignored }
            onOpen(selected)
            return .handled
        }
        .onKeyPress(.escape) {
            guard model.selected != nil else { return .ignored }
            model.select(nil)
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Graph"))
        .accessibilityChildren {
            ForEach(model.graph.nodes) { node in
                // The label is set outright: the text of a button made here is not read out otherwise.
                Button { onOpen(node.id) } label: { accessibilityName(of: node) }
                    .accessibilityLabel(accessibilityName(of: node))
            }
        }
        .onAppear {
            model.appeared(reduceMotion: reduceMotion)
            isFocused = true
        }
        .onDisappear { model.disappeared() }
        .onChange(of: reduceMotion) { _, reduce in model.reduceMotion = reduce }
    }

    // MARK: - Pointer

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isFocused = true
                let distance = hypot(value.translation.width, value.translation.height)
                let moved = distance > Layout.Editor.clickSlop
                switch drag {
                case nil:
                    if let index = model.node(at: value.startLocation) {
                        drag = .node(index, moved: false)
                    } else {
                        drag = .view(from: model.offset, moved: false)
                    }
                    model.hover(at: nil)
                case let .node(index, wasMoved):
                    guard moved || wasMoved else { return }
                    drag = .node(index, moved: true)
                    model.drag(index, to: value.location)
                case let .view(from, wasMoved):
                    guard moved || wasMoved else { return }
                    drag = .view(from: from, moved: true)
                    model.setOffset(CGSize(width: from.width + value.translation.width, height: from.height + value.translation.height))
                }
            }
            .onEnded { value in
                defer { drag = nil }
                switch drag {
                case let .node(index, moved):
                    if moved { model.endDrag(index) } else { click(model.graph.nodes[index].id) }
                case let .view(_, moved):
                    if !moved { model.select(nil) }
                case nil:
                    break
                }
                model.hover(at: value.location)
            }
    }

    /// A click selects; a second one on the same node soon after opens it.
    private func click(_ id: GraphNodeID) {
        let now = ProcessInfo.processInfo.systemUptime
        if let lastClick, lastClick.id == id, now - lastClick.time < NSEvent.doubleClickInterval {
            self.lastClick = nil
            onOpen(id)
            return
        }
        lastClick = (id, now)
        model.select(id)
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        guard model.isReady else { return }
        let graph = model.graph
        let positions = model.positions
        guard positions.count == graph.nodes.count else { return }
        let points = positions.map(model.screenPoint)
        let focus = model.focus.flatMap { $0 < graph.nodes.count ? $0 : nil }
        let near: Set<Int> = focus.map { Set(graph.neighbors[$0]) } ?? []
        let dimming = focus == nil ? 0 : model.dimming
        let selected = model.selectedIndex
        func isLit(_ index: Int) -> Bool { index == focus || near.contains(index) }
        // What does not pass the filter itself is fainter (plan 028) — until it is in focus.
        func strength(lit: Bool, outside: Bool) -> Double {
            let base = outside ? Layout.Graph.outsideOpacity : 1
            return lit ? base + (1 - base) * dimming : base * (1 - dimming * (1 - Layout.Graph.dimmedOpacity))
        }
        func opacity(_ index: Int) -> Double {
            strength(lit: isLit(index), outside: graph.nodes[index].isOutside)
        }

        for edge in graph.edges {
            var path = Path()
            path.move(to: points[edge.first])
            path.addLine(to: points[edge.second])
            let lit = focus != nil && (edge.first == focus || edge.second == focus)
            // A tie to a person, tag or project is thinner and fainter than a link (plan 029, P18).
            let isMembership = edge.kind == .membership
            var line = context
            line.opacity = strength(
                lit: lit, outside: graph.nodes[edge.first].isOutside || graph.nodes[edge.second].isOutside
            ) * (isMembership ? Layout.Graph.membershipOpacity : 1)
            line.stroke(
                path,
                with: .color(lit && dimming > 0 ? Palette.textSecondary : Palette.textTertiary),
                lineWidth: isMembership ? Layout.Graph.membershipWidth : Layout.Graph.edgeWidth
            )
        }

        let visible = CGRect(origin: .zero, size: size).insetBy(dx: -40, dy: -40)
        for (index, node) in graph.nodes.enumerated() where visible.contains(points[index]) {
            let radius = model.radius(of: node)
            let circle = Path(ellipseIn: CGRect(
                x: points[index].x - radius, y: points[index].y - radius, width: radius * 2, height: radius * 2
            ))
            var mark = context
            mark.opacity = opacity(index)
            let colour: Color = index == selected
                ? Palette.accent
                : (focus != nil && isLit(index) && dimming > 0 ? Palette.textPrimary : Palette.textSecondary)
            // The background first: the label colours are see-through, and links end at the node.
            context.fill(circle, with: .color(Palette.contentBackground))
            switch node.kind {
            case .note:
                mark.fill(circle, with: .color(colour))
            case .task(isCompleted: false):
                // A ring, like the task's circle in a list.
                mark.stroke(circle, with: .color(colour), lineWidth: Layout.Graph.ringWidth)
            case .task(isCompleted: true):
                mark.fill(circle, with: .color(index == selected ? Palette.accent : Palette.textTertiary))
            case .person, .tag, .project:
                // The sidebar's and pickers' own symbol, no circle: told apart by shape (P18).
                var symbol = mark.resolve(Image(systemName: Self.symbol(of: node.kind)))
                symbol.shading = .color(colour)
                let size = symbol.size
                let fit = radius * 2 / max(size.width, size.height, 1)
                let width = size.width * fit, height = size.height * fit
                mark.draw(symbol, in: CGRect(
                    x: points[index].x - width / 2, y: points[index].y - height / 2, width: width, height: height
                ))
            }
        }

        // Names fade in with the zoom; the node in focus and its neighbours always show theirs.
        let range = Layout.Graph.labelScale - Layout.Graph.labelHiddenScale
        let zoomed = Double(min(max((model.scale - Layout.Graph.labelHiddenScale) / range, 0), 1))
        for (index, node) in graph.nodes.enumerated() where visible.contains(points[index]) {
            let lit = focus != nil && isLit(index)
            // A person's, tag's or project's name always shows: there are few, and they guide (P18).
            let shown = node.center == nil ? zoomed : 1
            guard shown > 0 || lit else { continue }
            var label = context
            label.opacity = lit ? max(shown * opacity(index), dimming) : shown * opacity(index)
            let text = Text(verbatim: name(of: node))
                .font(Typography.small)
                .foregroundStyle(index == focus || index == selected ? Palette.textPrimary : Palette.textSecondary)
            label.draw(
                text,
                at: CGPoint(x: points[index].x, y: points[index].y + model.radius(of: node) + Layout.Graph.labelGap),
                anchor: .top
            )
        }
    }

    /// The symbol of a person, tag or project: the one the sidebar and the pickers use.
    private static func symbol(of kind: LinkGraph.Node.Kind) -> String {
        switch kind {
        case .person: "person"
        case .tag: "tag"
        case .project: "folder"
        case .note, .task: ""
        }
    }

    /// A node's name: its title, cut when long; "New Note" for a note without text.
    private func name(of node: LinkGraph.Node) -> String {
        var title = node.title
        if title.isEmpty {
            var resource: LocalizedStringResource = "New Note"
            resource.locale = locale
            title = String(localized: resource)
        }
        guard title.count > Layout.Graph.labelLength else { return title }
        return title.prefix(Layout.Graph.labelLength - 1).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// What VoiceOver reads for a node: its kind, name and how many links it has. Plain text: a
    /// text put together from other texts is not read out for these elements.
    private func accessibilityName(of node: LinkGraph.Node) -> Text {
        let title = name(of: node)
        var resource: LocalizedStringResource = switch node.kind {
        case .note: "Note: \(title), \(node.degree) links"
        case .task: "Task: \(title), \(node.degree) links"
        case .person: "Person: \(title), \(node.degree) items"
        case .tag: "Tag: \(title), \(node.degree) items"
        case .project: "Project: \(title), \(node.degree) items"
        }
        resource.locale = locale
        return Text(verbatim: String(localized: resource))
    }
}
