import SwiftUI

/// A navigation row in the sidebar: one monochrome SF Symbol and a title.
/// Styling (selection, size, tint) comes from the system sidebar list.
public struct SidebarRow: View {
    private let title: Text
    private let systemImage: String

    public init(_ title: Text, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    public init(_ titleKey: LocalizedStringKey, systemImage: String) {
        self.init(Text(titleKey), systemImage: systemImage)
    }

    public var body: some View {
        Label {
            title
        } icon: {
            Image(systemName: systemImage)
                .symbolRenderingMode(.monochrome)
        }
    }
}

#Preview("Sidebar — light") {
    SidebarRowPreview()
        .preferredColorScheme(.light)
}

#Preview("Sidebar — dark") {
    SidebarRowPreview()
        .preferredColorScheme(.dark)
}

private struct SidebarRowPreview: View {
    @State private var selection: Int? = 0

    var body: some View {
        List(selection: $selection) {
            SidebarRow(Text(verbatim: "Today"), systemImage: "sun.max").tag(0)
            SidebarRow(Text(verbatim: "Upcoming"), systemImage: "calendar").tag(1)
            SidebarRow(Text(verbatim: "All"), systemImage: "tray").tag(2)
            SidebarRow(Text(verbatim: "Notes"), systemImage: "note.text").tag(3)
        }
        .listStyle(.sidebar)
    }
}
