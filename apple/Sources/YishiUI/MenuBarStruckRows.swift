#if os(macOS)
import Foundation
import YishiCore

/// The rows of the menu bar panel that stay for a moment, struck through, after their task is completed.
struct MenuBarStruckRows {
    private struct Row {
        let entry: MenuBarDueTask
        let position: Int
    }

    private var completed: [Row] = []

    mutating func add(_ entry: MenuBarDueTask, at position: Int) {
        remove(entry.task.id)
        completed.append(Row(entry: entry, position: position))
    }

    mutating func remove(_ taskID: UUID) {
        completed.removeAll { $0.entry.task.id == taskID }
    }

    /// False once undo opens the task again, so its row is normal at once.
    func contains(_ taskID: UUID, tasks: [TaskItem]) -> Bool {
        completed.contains { $0.entry.task.id == taskID } && !tasks.contains { $0.id == taskID && !$0.isCompleted }
    }

    func rows(with remaining: [MenuBarDueTask], tasks: [TaskItem]) -> [MenuBarDueTask] {
        var rows = remaining
        for row in completed.sorted(by: { $0.position < $1.position }) where contains(row.entry.task.id, tasks: tasks) {
            rows.insert(row.entry, at: min(row.position, rows.count))
        }
        return rows
    }
}
#endif
