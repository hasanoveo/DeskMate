import Core
import Foundation

extension TaskAction {
    /// Name of the action in the Edit menu ("Undo Delete Task"); resolved in the
    /// app's launch language like the rest of the menus (D-016).
    var undoName: LocalizedStringResource {
        switch self {
        case .create: "New Task"
        case .delete: "Delete Task"
        case .complete: "Complete Task"
        case .reopen: "Reopen Task"
        case .editTitle: "Edit Title"
        case .editNotes: "Edit Notes"
        case .changeDeadline: "Change Deadline"
        case .changePriority: "Change Priority"
        case .changeProject: "Change Project"
        case .createProject: "New Project"
        case .renameProject: "Rename Project"
        case .deleteProject: "Delete Project"
        case .addTag: "Add Tag"
        case .removeTag: "Remove Tag"
        case .renameTag: "Rename Tag"
        case .deleteTag: "Delete Tag"
        case .addSubtask: "Add Subtask"
        case .completeSubtask: "Complete Subtask"
        case .reopenSubtask: "Reopen Subtask"
        case .editSubtask: "Edit Subtask"
        case .deleteSubtask: "Delete Subtask"
        case .createNote: "New Note"
        case .editNote: "Edit Note"
        case .deleteNote: "Delete Note"
        case .deleteNotes: "Delete Notes"
        case .addLink: "Add Link"
        case .removeLink: "Remove Link"
        case .agentChanges: "Agent Changes"
        case .externalChanges: "External Change"
        case .changePeople: "Change People"
        case .deleteTasks: "Delete Tasks"
        case .deleteItems: "Delete Items"
        case .completeTasks: "Complete Tasks"
        case .reopenTasks: "Reopen Tasks"
        case .createPerson: "New Person"
        case .editPerson: "Edit Person"
        case .deletePerson: "Delete Person"
        }
    }
}
