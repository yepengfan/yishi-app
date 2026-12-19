#if DEBUG
import Foundation

/// Debug-only demo fixtures for Xcode Previews, explicit `--seed-demo` launches, and tests.
public enum FocusSeedData {
    private static let q1TaskID = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
    private static let q2EvalTaskID = UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID()
    private static let q2ReadingTaskID = UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID()
    private static let q2PolishTaskID = UUID(uuidString: "44444444-4444-4444-4444-444444444444") ?? UUID()
    private static let q2CdkTaskID = UUID(uuidString: "55555555-5555-5555-5555-555555555555") ?? UUID()
    private static let q3InvoiceTaskID = UUID(uuidString: "66666666-6666-6666-6666-666666666666") ?? UUID()
    private static let q3DomainTaskID = UUID(uuidString: "77777777-7777-7777-7777-777777777777") ?? UUID()
    private static let q4SnapStartTaskID = UUID(uuidString: "88888888-8888-8888-8888-888888888888") ?? UUID()
    private static let q4CleanupTaskID = UUID(uuidString: "99999999-9999-9999-9999-999999999999") ?? UUID()
    private static let doneLiveActivityTaskID = UUID(uuidString: "10101010-1010-1010-1010-101010101010") ?? UUID()
    private static let doneDesignSystemTaskID = UUID(uuidString: "20202020-2020-2020-2020-202020202020") ?? UUID()

    public static func makeInitialSnapshot(now: Date, includeRecurringTask: Bool = false) -> FocusStoreSnapshot {
        let queueSeed = DebugQueueSeedData.makeSeedQueuesAndSessions(now: now)
        var tasks = makeSeedTasks(now: now)
        if includeRecurringTask, let index = tasks.firstIndex(where: { $0.id == q1TaskID }),
           let deadline = tasks[index].deadline {
            tasks[index].notes = String(localized: "Review progress and share next steps.", bundle: .module)
            tasks[index].recurrenceSeriesID = UUID()
            tasks[index].recurrence = TaskRecurrenceSchedule(
                rule: TaskRepeatRule(.weekly), anchor: deadline, calendar: .current
            )
        }
        return FocusStoreSnapshot(
            tasks: tasks,
            queues: queueSeed.queues,
            sessions: makeSeedSessions(now: now) + queueSeed.sessions,
            selectedTaskID: q1TaskID,
            selectedPresetMinutes: FocusPreset.classic.minutes
        )
    }

    public static func makeReminderProofTasks(now: Date) -> [TaskItem] {
        let due = now.addingTimeInterval(45)
        return [
            TaskItem(
                title: String(localized: "File the quarterly expense report with supporting receipts", bundle: .module),
                importanceScore: 0.95, deadline: due, reminder: .atTime, userOverrideMinutes: 60
            ),
            TaskItem(
                title: String(localized: "Review the database chapter on transaction isolation", bundle: .module),
                importanceScore: 0.8, deadline: due, reminder: .atTime, userOverrideMinutes: 50
            ),
            TaskItem(
                title: String(localized: "Prepare the offline test cases for duration estimates", bundle: .module),
                importanceScore: 0.65, deadline: due, reminder: .atTime, userOverrideMinutes: 40
            )
        ]
    }

    public static func setMenuBarDeadlines(
        in snapshot: inout FocusStoreSnapshot, now: Date, includeDueTasks: Bool, calendar: Calendar = .current
    ) {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        for index in snapshot.tasks.indices where !snapshot.tasks[index].isCompleted {
            snapshot.tasks[index].deadline = nil
            snapshot.tasks[index].isDueAllDay = false
            snapshot.tasks[index].reminder = nil
            snapshot.tasks[index].recurrence = nil
            snapshot.tasks[index].recurrenceSeriesID = nil
        }
        guard includeDueTasks else { return }
        for index in snapshot.tasks.indices where !snapshot.tasks[index].isCompleted {
            let allDay = index >= 6
            let deadline = allDay ? TaskItem.encodedAllDayDeadline(for: today, calendar: calendar)
                : calendar.date(bySettingHour: 9 + index, minute: 30, second: 0, of: index == 0 ? yesterday : today) ?? today
            snapshot.tasks[index].deadline = deadline
            snapshot.tasks[index].isDueAllDay = allDay
            if index == 1 {
                snapshot.tasks[index].userOverrideMinutes = 45
                snapshot.tasks[index].recurrenceSeriesID = UUID()
                snapshot.tasks[index].recurrence = TaskRecurrenceSchedule(
                    rule: TaskRepeatRule(.daily), anchor: deadline, calendar: calendar
                )
            }
        }
    }

    #if os(macOS)
    public static func setMenuBarPanelFixture(in snapshot: inout FocusStoreSnapshot, now: Date, empty: Bool) {
        setMenuBarDeadlines(in: &snapshot, now: now, includeDueTasks: !empty)
        if empty { snapshot.sessions.removeAll() }
        guard !empty, let first = snapshot.tasks.firstIndex(where: { $0.id == q1TaskID }) else { return }
        let title = String(localized: "Quarterly review report", bundle: .module)
        snapshot.tasks[first].title = title
        snapshot.tasks[first].steps = [
            TaskStep(title: String(localized: "Collect quarterly data", bundle: .module), isDone: true, order: 0),
            TaskStep(title: String(localized: "Write the first draft", bundle: .module), order: 1),
            TaskStep(title: String(localized: "Ask a colleague to review", bundle: .module), order: 2),
        ]
        snapshot.tasks.removeAll { $0.id == q2PolishTaskID || $0.id == q4CleanupTaskID }
    }

    @MainActor
    public static func moveReadingToTopOfToday(in engine: PomodoroEngine, calendar: Calendar = .current) {
        var order = engine.menuBarDueTasks(calendar: calendar).map(\.task.id)
        guard let index = order.firstIndex(of: q2ReadingTaskID) else { return }
        order.insert(order.remove(at: index), at: 0)
        engine.setTodayTaskOrder(order, calendar: calendar)
    }
    #endif

    private static func makeSeedTasks(now: Date) -> [TaskItem] {
        makeImportantSeedTasks(now: now) + makeNormalSeedTasks(now: now) + makeCompletedSeedTasks(now: now)
    }

    private static func makeImportantSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: q1TaskID,
                title: String(localized: "Finalize DynamoDB single-table design", bundle: .module),
                estimatedPomodoros: 6,
                importanceScore: 0.86,
                deadline: now.addingTimeInterval(13 * 3600),
                userOverrideMinutes: 165,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-6 * 3600)
            ),
            TaskItem(
                id: q2EvalTaskID,
                title: String(localized: "Write offline tests for AI estimates", bundle: .module),
                estimatedPomodoros: 6,
                importanceScore: 0.80,
                deadline: now.addingTimeInterval(46 * 3600),
                userOverrideMinutes: 150,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-5 * 3600)
            ),
            TaskItem(
                id: q2ReadingTaskID,
                title: String(localized: "Read DDIA chapter 7 on isolation", bundle: .module),
                estimatedPomodoros: 2,
                importanceScore: 0.72,
                deadline: nil,
                userOverrideMinutes: 50,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-4.5 * 3600)
            ),
            TaskItem(
                id: q2PolishTaskID,
                title: String(localized: "Review iOS 27 Liquid Glass animations", bundle: .module),
                estimatedPomodoros: 1,
                importanceScore: 0.62,
                deadline: now.addingTimeInterval(72 * 3600),
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-4 * 3600)
            ),
            TaskItem(
                id: q2CdkTaskID,
                title: String(localized: "List CDK deployment permissions", bundle: .module),
                estimatedPomodoros: 3,
                importanceScore: 0.56,
                deadline: now.addingTimeInterval(156 * 3600),
                userOverrideMinutes: 75,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-3.5 * 3600)
            )
        ]
    }

    private static func makeNormalSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: q3InvoiceTaskID,
                title: String(localized: "Review and submit expense receipts", bundle: .module),
                estimatedPomodoros: 1,
                importanceScore: 0.28,
                deadline: now.addingTimeInterval(2.5 * 3600),
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-3 * 3600)
            ),
            TaskItem(
                id: q3DomainTaskID,
                title: String(localized: "Renew domain and check SSL renewal", bundle: .module),
                estimatedPomodoros: 1,
                importanceScore: 0.17,
                deadline: now.addingTimeInterval(4.5 * 3600),
                userOverrideMinutes: 20,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-2.5 * 3600)
            ),
            TaskItem(
                id: q4SnapStartTaskID,
                title: String(localized: "Research Lambda SnapStart cold starts", bundle: .module),
                estimatedPomodoros: 2,
                importanceScore: 0.27,
                deadline: now.addingTimeInterval(96 * 3600),
                userOverrideMinutes: 50,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-2 * 3600)
            ),
            TaskItem(
                id: q4CleanupTaskID,
                title: String(localized: "Organize Desktop and Downloads", bundle: .module),
                estimatedPomodoros: 1,
                importanceScore: 0.15,
                deadline: nil,
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-1.5 * 3600)
            )
        ]
    }

    private static func makeCompletedSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: doneLiveActivityTaskID,
                title: String(localized: "Test the iOS Dynamic Island Live Activity", bundle: .module),
                estimatedPomodoros: 2,
                importanceScore: 0.84,
                deadline: nil,
                userOverrideMinutes: 50,
                isCompleted: true,
                createdAt: now.addingTimeInterval(-8 * 3600),
                completedAt: now.addingTimeInterval(-1.8 * 3600)
            ),
            TaskItem(
                id: doneDesignSystemTaskID,
                title: String(localized: "Document the design system and SwiftLint checks", bundle: .module),
                estimatedPomodoros: 2,
                importanceScore: 0.72,
                deadline: nil,
                userOverrideMinutes: 50,
                isCompleted: true,
                createdAt: now.addingTimeInterval(-32 * 3600),
                completedAt: now.addingTimeInterval(-26 * 3600)
            )
        ]
    }

    private static func makeSeedSessions(now: Date) -> [FocusSession] {
        [
            FocusSession(
                id: UUID(uuidString: "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee") ?? UUID(),
                taskID: doneLiveActivityTaskID,
                taskTitle: String(localized: "Test the iOS Dynamic Island Live Activity", bundle: .module),
                startedAt: now.addingTimeInterval(-5.5 * 3600),
                endedAt: now.addingTimeInterval(-5.5 * 3600 + 32 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 32 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa") ?? UUID(),
                taskID: q2EvalTaskID,
                taskTitle: String(localized: "Write offline tests for AI estimates", bundle: .module),
                startedAt: now.addingTimeInterval(-4.8 * 3600),
                endedAt: now.addingTimeInterval(-4.8 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: String(localized: "Finalize DynamoDB single-table design", bundle: .module),
                startedAt: now.addingTimeInterval(-3.4 * 3600),
                endedAt: now.addingTimeInterval(-3.4 * 3600 + 14 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 14 * 60,
                outcome: .interrupted
            ),
            FocusSession(
                id: UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccccc") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: String(localized: "Finalize DynamoDB single-table design", bundle: .module),
                startedAt: now.addingTimeInterval(-2.2 * 3600),
                endedAt: now.addingTimeInterval(-2.2 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "dddddddd-dddd-dddd-dddd-dddddddddddd") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: String(localized: "Finalize DynamoDB single-table design", bundle: .module),
                startedAt: now.addingTimeInterval(-1.1 * 3600),
                endedAt: now.addingTimeInterval(-1.1 * 3600 + 28 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 28 * 60,
                outcome: .completed
            )
        ]
    }
}
#endif
