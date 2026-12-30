import Foundation

extension PomodoroEngine {
    /// Runs one press. True when it completed a task or queue item, or started or stopped a timer.
    public func completesOrChangesTimer(_ press: () -> Void) -> Bool {
        let completed = completedCount
        let session = activeSession?.sessionID
        press()
        return completedCount > completed || activeSession?.sessionID != session
    }

    private var completedCount: Int {
        queues.reduce(tasks.count(where: \.isCompleted)) { $0 + $1.items.count(where: \.isCompleted) }
    }
}
