#if DEBUG
import Foundation

/// Debug-only nested step fixtures for `--demo-nested-steps`: a report task and a book queue item,
/// each with steps split into child steps and notes.
extension FocusSeedData {
    public static let nestedStepsTaskID = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()

    public static func seedNestedSteps(in snapshot: inout FocusStoreSnapshot) {
        if let index = snapshot.tasks.firstIndex(where: { $0.id == nestedStepsTaskID }) {
            snapshot.tasks[index].title = String(localized: "Write the quarterly review report", bundle: .module)
            snapshot.tasks[index].steps = reportSteps()
        }
        if let queue = snapshot.queues.firstIndex(where: { $0.id == DebugQueueSeedData.readingQueueID }),
           let head = snapshot.queues[queue].items.firstIndex(where: { !$0.isCompleted }) {
            snapshot.queues[queue].items[head].title = String(localized: "DDIA, 2nd edition", bundle: .module)
            snapshot.queues[queue].items[head].steps = bookSteps()
        }
        // One queue keeps Reading among the suggestions and on screen without scrolling.
        snapshot.queues.removeAll { $0.id != DebugQueueSeedData.readingQueueID }
    }

    private static func step(
        _ title: String.LocalizationValue, done: Bool = false, order: Int, notes: String.LocalizationValue? = nil,
        parent: TaskStep? = nil
    ) -> TaskStep {
        TaskStep(
            title: String(localized: title, bundle: .module), isDone: done, order: Double(order),
            notes: notes.map { String(localized: $0, bundle: .module) } ?? "", parentID: parent?.id
        )
    }

    private static func reportSteps() -> [TaskStep] {
        let charts = step("Draw three trend charts", order: 1)
        return [
            step("Collect project data", done: true, order: 0),
            charts,
            step("Lead time", done: true, order: 0, parent: charts),
            step("Defect rate", order: 1, parent: charts),
            step("Plan completion rate", order: 2, notes: "Count only the Q1 and Q2 commitments", parent: charts),
            step(
                "Write problems and improvements", order: 2,
                notes: "List the three most painful problems first, then the improvements"
            ),
            step("Send to the team to read ahead", order: 3),
            step("Go through it at Friday's meeting", order: 4),
        ]
    }

    private static func bookSteps() -> [TaskStep] {
        let replication = step("Chapter 5 Replication", order: 4, notes: "Focus: read consistency under replication lag")
        let chapters: [TaskStep] = [
            step("Chapter 1 Reliable, scalable, maintainable", done: true, order: 0),
            step("Chapter 2 Data models and query languages", done: true, order: 1),
            step("Chapter 3 Storage and retrieval", done: true, order: 2),
            step("Chapter 4 Encoding and evolution", done: true, order: 3),
            replication,
            step("Chapter 6 Partitioning", order: 5),
            step("Chapter 7 Transactions", order: 6),
            step("Chapter 8 The trouble with distributed systems", order: 7),
            step("Chapter 9 Consistency and consensus", order: 8),
            step("Chapter 10 Batch processing", order: 9),
            step("Chapter 11 Stream processing", order: 10),
            step("Chapter 12 The future of data systems", order: 11),
        ]
        let sections: [TaskStep] = [
            step("5.1 Leaders and followers", done: true, order: 0, parent: replication),
            step(
                "5.2 Problems with replication lag", order: 1,
                notes: "Read your own writes, monotonic reads, consistent prefix reads: one example each",
                parent: replication
            ),
            step("5.3 Multi-leader replication", order: 2, parent: replication),
            step("5.4 Leaderless replication", order: 3, parent: replication),
        ]
        return chapters + sections
    }
}
#endif
