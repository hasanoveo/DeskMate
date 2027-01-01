import AppKit
import Core
import DesignSystem
import SwiftUI

/// The graph of links as the window shows it (plan 023, B): where each node is, how the view
/// looks at them (zoom and position), and which node is selected or under the pointer.
///
/// Nodes are placed by `GraphLayout`. It is run frame by frame only while something moves — after
/// the graph opens, while a node is dragged, when the data changes — and then stops, so a graph
/// at rest costs nothing (DESIGN.md §1.9). With Reduce Motion nothing is animated at all.
@MainActor
@Observable
final class GraphModel {
    private(set) var graph = LinkGraph.empty
    /// Where each node is, in the graph's own plane; in the order of `graph.nodes`.
    private(set) var positions: [GraphPoint] = []
    /// Whether the first layout is ready; nothing is drawn before.
    private(set) var isReady = false
    /// How much larger than life the graph is drawn.
    private(set) var scale: CGFloat = 1
    /// Where the centre of the graph's plane is, from the centre of the view.
    private(set) var offset: CGSize = .zero
    /// The selected node.
    private(set) var selected: GraphNodeID?
    /// The node under the pointer.
    private(set) var hovered: Int?
    /// The node whose neighbourhood is brought out; kept while its highlight fades away.
    private(set) var focus: Int?
    /// How far the rest is dimmed: 0 — not at all, 1 — fully.
    private(set) var dimming: Double = 0
    /// Whether the Graph section is on screen (View → Zoom In and the like are enabled).
    private(set) var isShown = false
    /// A note to select and centre once the graph is on screen ("Show in Graph").
    var pendingFocus: ItemRef?
    /// What the graph is narrowed to (plan 028); kept while the app runs, like the zoom.
    private(set) var filter = GraphFilter.all
    /// The layers shown on top of the links (plan 029): people, tags, projects; none at first,
    /// and kept while the app runs, like the filter.
    private(set) var layers: GraphLayers = []
    /// Whether the filter's picker is open.
    var isFilterPresented = false
    /// Whether the Graph section is on screen and has something to filter by: a project or tag
    /// with a linked item, or a filter to let go of. The graph itself may be empty meanwhile —
    /// under a filter nothing passes — so this is not `isShown`.
    private(set) var canFilter = false

    @ObservationIgnored var reduceMotion = false
    /// Where the canvas is in its window, from the top left of the window's content.
    @ObservationIgnored var frameInWindow: CGRect = .zero
    /// Whether something lies over the graph (the ⌘K palette): scrolling is then not the graph's.
    @ObservationIgnored var isCovered = false
    @ObservationIgnored private var viewSize: CGSize = .zero
    @ObservationIgnored private var layout = GraphLayout(nodeCount: 0, edges: [])
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var preparation: Task<Void, Never>?
    @ObservationIgnored private var needsFit = true
    /// The filter of the graph on screen: under another one the graph is laid out anew.
    @ObservationIgnored private var shownFilter = GraphFilter.all
    /// The layers of the graph on screen: under others the graph is laid out anew.
    @ObservationIgnored private var shownLayers: GraphLayers = []
    @ObservationIgnored private var scrollMonitor: Any?
    /// Where the pointer is over the graph: nodes move under it while it rests.
    @ObservationIgnored private var pointer: CGPoint?

    /// The index of the selected node.
    var selectedIndex: Int? { selected.flatMap { graph.index(of: $0) } }

    // MARK: - Data

    /// Narrows the graph to some projects and tags; `.all` shows every link again.
    func setFilter(_ new: GraphFilter) {
        guard new != filter else { return }
        filter = new
    }

    /// Turns a layer on or off (plan 029).
    func toggle(_ layer: GraphLayers) {
        layers.formSymmetricDifference(layer)
    }

    /// Shows exactly these layers.
    func setLayers(_ new: GraphLayers) {
        guard new != layers else { return }
        layers = new
    }

    /// The window says whether there is something to filter by; `false` outside the Graph section.
    func setCanFilter(_ canFilter: Bool) {
        guard canFilter != self.canFilter else { return }
        self.canFilter = canFilter
        if !canFilter { isFilterPresented = false }
    }

    /// Opens the filter's picker (View → Filter…, the palette).
    func presentFilter() {
        guard canFilter else { return }
        isFilterPresented = true
    }

    /// Shows `new`, the graph under `filter` and `layers`. The first graph is laid out from
    /// scratch, out of sight; after a change the nodes that stay keep their places and new ones
    /// appear next to a neighbour. Under another filter or other layers the graph is a new
    /// picture: laid out from scratch and fitted, like the first one — the layout that keeps
    /// places is made for a node or two, not for dozens at once.
    func show(_ new: LinkGraph, under filter: GraphFilter, layers: GraphLayers) {
        // "Show in Graph" asks for a note the filter leaves out: the filter gives way, and the
        // whole graph comes next.
        if let pendingFocus, !filter.isEmpty, new.index(of: pendingFocus) == nil {
            setFilter(.all)
            return
        }
        let isRefiltered = shownFilter != filter || shownLayers != layers
        shownFilter = filter
        shownLayers = layers
        guard new != graph || (!isReady && preparation == nil) else { return }
        let old = graph, oldPositions = positions
        graph = new
        if let selected, new.index(of: selected) == nil { self.selected = nil }
        hovered = nil
        updateFocus()
        preparation?.cancel()
        preparation = nil

        guard !isRefiltered, isReady, !old.isEmpty, oldPositions.count == old.nodes.count, !new.isEmpty else {
            prepare(new)
            return
        }
        let oldIndex = Dictionary(uniqueKeysWithValues: old.nodes.enumerated().map { ($1.id, $0) })
        var known: [Int: GraphPoint] = [:]
        var near: [Int: Int] = [:]
        for (index, node) in new.nodes.enumerated() {
            if let before = oldIndex[node.id] { known[index] = oldPositions[before] }
        }
        for index in new.nodes.indices where known[index] == nil {
            if let neighbour = new.neighbors[index].first(where: { known[$0] != nil }) { near[index] = neighbour }
        }
        layout = GraphLayout(nodeCount: new.nodes.count, edges: new.edges, known: known, near: near, energy: 0.3)
        if reduceMotion {
            while !layout.isSettled { layout.step() }
        }
        positions = layout.positions
        applyPendingFocus()
        run()
    }

    private func prepare(_ graph: LinkGraph) {
        isReady = false
        positions = []
        needsFit = true
        guard !graph.isEmpty else {
            layout = GraphLayout(nodeCount: 0, edges: [])
            return
        }
        let fresh = GraphLayout(graph: graph)
        let leaving = reduceMotion ? 0 : 0.3
        preparation = Task { [weak self] in
            let prepared = await Task.detached(priority: .userInitiated) {
                var layout = fresh
                layout.prepare(leaving: leaving)
                return layout
            }.value
            guard !Task.isCancelled, let self else { return }
            self.preparation = nil
            self.layout = prepared
            self.positions = prepared.positions
            self.isReady = true
            self.fitIfNeeded()
            self.applyPendingFocus()
            self.run()
        }
    }

    // MARK: - On and off screen

    func appeared(reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        isShown = true
        installScrollMonitor()
        applyPendingFocus()
        run()
    }

    /// The section is left: nothing runs while it is not on screen.
    func disappeared() {
        isShown = false
        loop?.cancel()
        loop = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        if hovered != nil {
            hovered = nil
            updateFocus()
            dimming = focus == nil ? 0 : 1
        }
    }

    func resized(to size: CGSize) {
        viewSize = size
        fitIfNeeded()
    }

    // MARK: - Moving

    /// Runs the simulation and the highlight's fade frame by frame until both are at rest.
    private func run() {
        guard loop == nil, isShown, isReady else { return }
        if reduceMotion {
            dimming = focus == nil ? 0 : 1
            if focus != nil, hovered == nil, selectedIndex == nil { focus = nil }
            return
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let model = self, model.advance() else { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
            self?.loop = nil
        }
    }

    /// One frame. `false` once nothing moves any more.
    private func advance() -> Bool {
        var moving = false
        if !layout.isSettled {
            layout.step()
            positions = layout.positions
            moving = true
            // Come to rest: what is under the resting pointer may have changed.
            if layout.isSettled, let pointer { hover(at: pointer) }
        }
        let target: Double = (hovered ?? selectedIndex) == nil ? 0 : 1
        if dimming != target {
            let step = 0.016 / Motion.fast
            dimming = target > dimming ? min(1, dimming + step) : max(0, dimming - step)
            if dimming == 0 { focus = nil }
            moving = true
        }
        return moving
    }

    private func updateFocus() {
        if let index = hovered ?? selectedIndex { focus = index }
        if let focus, focus >= graph.nodes.count { self.focus = nil }
        run()
    }

    // MARK: - Looking

    func screenPoint(_ point: GraphPoint) -> CGPoint {
        CGPoint(
            x: viewSize.width / 2 + offset.width + point.x * scale,
            y: viewSize.height / 2 + offset.height + point.y * scale
        )
    }

    func graphPoint(_ point: CGPoint) -> GraphPoint {
        GraphPoint(
            x: (point.x - viewSize.width / 2 - offset.width) / scale,
            y: (point.y - viewSize.height / 2 - offset.height) / scale
        )
    }

    /// A node's radius on screen: larger for more links — a centre for more members, up to a
    /// limit (plan 029, P21) — and a little with the zoom.
    func radius(of node: LinkGraph.Node) -> CGFloat {
        let count = Double(max(node.degree, 1) - 1)
        let (least, most) = node.center == nil
            ? (Layout.Graph.nodeMin, Layout.Graph.nodeMax)
            : (Layout.Graph.centerMin, Layout.Graph.centerMax)
        let size = least + (most - least) * min(1, count.squareRoot() / 3)
        return size * min(max(scale, 0.6), 1.4)
    }

    /// The node at a point of the view, the nearest when several are close.
    func node(at point: CGPoint) -> Int? {
        var best: (index: Int, distance: CGFloat)?
        for (index, node) in graph.nodes.enumerated() where index < positions.count {
            let centre = screenPoint(positions[index])
            let distance = hypot(centre.x - point.x, centre.y - point.y)
            if distance <= radius(of: node) + Layout.Graph.hitSlop, distance < (best?.distance ?? .infinity) {
                best = (index, distance)
            }
        }
        return best?.index
    }

    private func fitIfNeeded() {
        guard needsFit, isReady, viewSize.width > 0, viewSize.height > 0 else { return }
        needsFit = false
        fit()
    }

    /// Shows all of the graph, no larger than life.
    func fit() {
        guard let bounds = layout.bounds, viewSize.width > 0, viewSize.height > 0 else { return }
        let margin = Layout.Graph.fitMargin
        let width = max(bounds.max.x - bounds.min.x, 1), height = max(bounds.max.y - bounds.min.y, 1)
        let fitted = min((viewSize.width - 2 * margin) / width, (viewSize.height - 2 * margin) / height, 1)
        scale = min(max(fitted, Layout.Graph.minScale), Layout.Graph.maxScale)
        let centre = GraphPoint(x: (bounds.min.x + bounds.max.x) / 2, y: (bounds.min.y + bounds.max.y) / 2)
        offset = CGSize(width: -centre.x * scale, height: -centre.y * scale)
    }

    /// Zooms to `newScale`, keeping the point of the graph under `anchor` (the view's centre by
    /// default) where it is.
    func zoom(to newScale: CGFloat, around anchor: CGPoint? = nil) {
        let anchor = anchor ?? CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        let fixed = graphPoint(anchor)
        scale = min(max(newScale, Layout.Graph.minScale), Layout.Graph.maxScale)
        offset = CGSize(
            width: anchor.x - viewSize.width / 2 - fixed.x * scale,
            height: anchor.y - viewSize.height / 2 - fixed.y * scale
        )
    }

    func zoomIn() { zoom(to: scale * Layout.Graph.zoomStep) }
    func zoomOut() { zoom(to: scale / Layout.Graph.zoomStep) }

    func pan(by delta: CGSize) {
        offset = CGSize(width: offset.width + delta.width, height: offset.height + delta.height)
    }

    func setOffset(_ offset: CGSize) { self.offset = offset }

    /// Brings a node to the middle of the view.
    private func centre(on index: Int) {
        guard index < positions.count else { return }
        offset = CGSize(width: -positions[index].x * scale, height: -positions[index].y * scale)
    }

    /// Scrolls just enough for a node to be in view.
    private func reveal(_ index: Int) {
        guard index < positions.count, viewSize.width > 0 else { return }
        let point = screenPoint(positions[index])
        let margin = Layout.Graph.fitMargin
        let visible = CGRect(origin: .zero, size: viewSize).insetBy(dx: margin, dy: margin)
        if !visible.contains(point) { centre(on: index) }
    }

    // MARK: - Pointer and keyboard

    func hover(at point: CGPoint?) {
        pointer = point
        let index = point.flatMap { node(at: $0) }
        guard index != hovered else { return }
        hovered = index
        updateFocus()
    }

    func select(_ id: GraphNodeID?) {
        guard id != selected else { return }
        selected = id
        updateFocus()
    }

    /// Holds a node under the pointer while it is dragged; its neighbours follow.
    func drag(_ index: Int, to point: CGPoint) {
        layout.pin(index, at: graphPoint(point))
        positions = layout.positions
        if !reduceMotion {
            layout.warm()
            run()
        }
    }

    func endDrag(_ index: Int) {
        layout.pin(index, at: nil)
        if !reduceMotion {
            layout.warm()
            run()
        }
    }

    /// Moves the selection to the nearest node in a direction (the arrow keys). Without a
    /// selection the node nearest to the middle of the view is selected.
    func moveSelection(dx: CGFloat, dy: CGFloat) {
        guard isReady, !graph.isEmpty else { return }
        guard let current = selectedIndex, current < positions.count else {
            let middle = graphPoint(CGPoint(x: viewSize.width / 2, y: viewSize.height / 2))
            if let nearest = positions.indices.min(by: { positions[$0].distance(to: middle) < positions[$1].distance(to: middle) }) {
                hovered = nil
                select(graph.nodes[nearest].id)
                updateFocus()
                reveal(nearest)
            }
            return
        }
        let from = positions[current]
        var best: (index: Int, cost: Double)?
        for index in positions.indices where index != current {
            let along = (positions[index].x - from.x) * dx + (positions[index].y - from.y) * dy
            let across = abs((positions[index].x - from.x) * dy - (positions[index].y - from.y) * dx)
            // Only what lies in that direction, and rather straight ahead than off to the side.
            guard along > 0, across <= along * 2 else { continue }
            let cost = along + across * 2
            if cost < (best?.cost ?? .infinity) { best = (index, cost) }
        }
        guard let best else { return }
        // The keyboard leads now: the node the pointer happens to rest on no longer holds the focus.
        hovered = nil
        select(graph.nodes[best.index].id)
        updateFocus()
        reveal(best.index)
    }

    /// Selects and centres the note asked for with "Show in Graph", once the graph shows it. A
    /// filter that leaves the note out gives way (plan 028): the whole graph comes next, and the
    /// note is selected in it.
    private func applyPendingFocus() {
        guard isShown, isReady, let ref = pendingFocus else { return }
        guard let index = graph.index(of: ref) else {
            if filter.isEmpty { pendingFocus = nil } else { setFilter(.all) }
            return
        }
        pendingFocus = nil
        select(.item(ref))
        scale = max(scale, 1)
        centre(on: index)
    }

    // MARK: - Scrolling

    /// Scrolling over the graph moves it, and with ⌘ zooms it. A local monitor, since a canvas
    /// gets no scroll events of its own; it acts only on scrolls over the canvas in the main
    /// window, and not while something lies over the graph (the ⌘K palette).
    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.isShown, !self.isCovered, let window = event.window,
                  window.identifier?.rawValue.hasPrefix(WindowID.main) == true, let content = window.contentView
            else { return event }
            // The canvas's frame is measured from the top left of the window's content.
            let point = CGPoint(x: event.locationInWindow.x, y: content.bounds.height - event.locationInWindow.y)
            guard self.frameInWindow.contains(point) else { return event }
            let location = CGPoint(x: point.x - self.frameInWindow.minX, y: point.y - self.frameInWindow.minY)
            if event.modifierFlags.contains(.command) {
                self.zoom(to: self.scale * (1 + event.scrollingDeltaY * 0.01), around: location)
            } else {
                self.pan(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
            }
            return nil
        }
    }
}
