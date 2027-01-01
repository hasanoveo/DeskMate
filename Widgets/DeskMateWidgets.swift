import SwiftUI
import WidgetKit

@main
struct DeskMateWidgets: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        NoteWidget()
        NotesWidget()
    }
}
