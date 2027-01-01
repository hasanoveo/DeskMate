import Core
import DesignSystem
import SwiftUI

/// The toolbar button of the graph's filter (plan 028): opens a picker of projects, tags and
/// people (plan 029). Tinted while the graph is narrowed. The layers have their own button
/// (`GraphLayersMenu`, plan 031).
struct GraphFilterButton: View {
    let model: GraphModel
    let library: TaskLibrary

    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var model = model
        let choices = GraphFilter.choices(in: library, layers: .all)
        let isOn = !model.filter.isEmpty
        // One container holds the popover: the button under it changes its style with the filter,
        // and the picker has to stay open across that.
        ZStack {
            if isOn {
                button.buttonStyle(.borderedProminent)
            } else {
                button
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        // Nothing to choose from or turn on: no item of the graph has a project, a tag or a person.
        .disabled(!model.canFilter)
        .popover(isPresented: $model.isFilterPresented, arrowEdge: .bottom) {
            // A popover does not take the window's language along (like the other pickers).
            picker(choices: choices).environment(\.locale, locale)
        }
    }

    private var button: some View {
        Button {
            if model.isFilterPresented { model.isFilterPresented = false } else { model.presentFilter() }
        } label: {
            Label("Filter", systemImage: "line.3.horizontal.decrease")
        }
        .help(Text("Filter (⌥⌘F)"))
    }

    /// Projects, then tags, each in the sidebar's order, then people alphabetically; only those
    /// with something the graph can show — with every layer on, whichever are on now (plan 031,
    /// B3) — and the chosen ones, so they can always be let go of.
    private func picker(choices: GraphFilter) -> some View {
        let filter = model.filter
        let projects = library.sortedProjects(locale: locale)
            .filter { choices.projects.contains($0.id) || filter.projects.contains($0.id) }
            .map { PickerPopover.Option(id: $0.id, name: $0.name, group: 0) }
        let tags = library.sortedTags(locale: locale)
            .filter { choices.tags.contains($0.id) || filter.tags.contains($0.id) }
            .map { PickerPopover.Option(id: $0.id, name: $0.name, group: 1) }
        let people = library.sortedPeople(locale: locale)
            .filter { choices.people.contains($0.id) || filter.people.contains($0.id) }
            .map { PickerPopover.Option(id: $0.id, name: $0.name, group: 2) }
        return PickerPopover(
            mode: .multiple,
            prompt: Text("Project, tag or person"),
            options: projects + tags + people,
            chosen: filter.projects.union(filter.tags).union(filter.people),
            cleanName: { _ in nil },
            onPick: { id in
                var filter = model.filter
                guard let id else { return }
                filter.toggle(id, in: library)
                model.setFilter(filter)
            },
            onCreate: nil,
            onClose: { model.isFilterPresented = false },
            emptyText: Text("No results"),
            groupTitles: [Text("Projects"), Text("Tags"), Text("People")]
        )
    }
}

/// The toolbar menu of the graph's layers (plan 031, B1): people, tags and projects, each checked
/// while shown. The button itself is never tinted: the checks are in the menu.
struct GraphLayersMenu: View {
    let model: GraphModel

    var body: some View {
        Menu {
            layerToggle("People", .people)
            layerToggle("Tags", .tags)
            layerToggle("Projects", .projects)
        } label: {
            Label("Show", systemImage: "square.3.layers.3d")
        }
        .menuIndicator(.hidden)
        .help(Text("Show"))
        // Nothing to show: no item of the graph has a project, a tag or a person.
        .disabled(!model.canFilter)
    }

    private func layerToggle(_ title: LocalizedStringKey, _ layer: GraphLayers) -> some View {
        Toggle(title, isOn: Binding(
            get: { model.layers.contains(layer) },
            set: { _ in model.toggle(layer) }
        ))
    }
}
