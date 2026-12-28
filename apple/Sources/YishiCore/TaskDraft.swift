import Foundation

/// The task fields an editor shows, as its controls hold them.
public struct TaskDraft: Equatable, Sendable {
    public var title: String
    public var importanceScore: Double
    public var deadline: Date?
    public var isDueAllDay: Bool
    public var reminder: TaskReminder?
    public var userOverrideMinutes: Int?
    public var notes: String
    public var repeatRule: TaskRepeatRule
    public var steps: [TaskStep]

    public init(
        title: String, importanceScore: Double, deadline: Date?, isDueAllDay: Bool, reminder: TaskReminder?,
        userOverrideMinutes: Int?, notes: String, repeatRule: TaskRepeatRule, steps: [TaskStep]
    ) {
        self.title = title
        self.importanceScore = importanceScore
        self.deadline = deadline
        self.isDueAllDay = deadline != nil && isDueAllDay
        self.reminder = deadline == nil ? nil : reminder
        self.userOverrideMinutes = userOverrideMinutes
        self.notes = notes
        self.repeatRule = repeatRule
        self.steps = steps
    }

    /// What an untouched editor of `task` holds, so a saved draft can be compared with it.
    public init(_ task: TaskItem, calendar: Calendar) {
        let due: Date? = if let deadline = task.deadline, !task.isDueAllDay {
            Self.dueDate(day: deadline, time: deadline, calendar: calendar)
        } else {
            task.deadline
        }
        self.init(
            title: Self.singleLine(task.title), importanceScore: task.importanceScore, deadline: due,
            isDueAllDay: task.isDueAllDay, reminder: task.reminder, userOverrideMinutes: task.userOverrideMinutes,
            notes: task.notes ?? "", repeatRule: task.recurrence?.rule ?? TaskRepeatRule(.never), steps: task.steps
        )
    }

    /// The time picker has whole minutes.
    public static func dueDate(day: Date, time: Date, calendar: Calendar) -> Date? {
        let time = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: day)
    }

    public static func singleLine(_ title: String) -> String {
        title.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension PomodoroEngine {
    /// Saves an editor that opened on `opened`. A field the person left alone keeps its current value,
    /// so a change made elsewhere while the editor was open survives.
    public func updateTask(_ taskID: UUID, from opened: TaskItem, to draft: TaskDraft, calendar: Calendar = .current) {
        guard let latest = tasks.first(where: { $0.id == taskID }) else { return }
        let before = TaskDraft(opened, calendar: calendar)
        func merged<Value: Equatable>(_ field: KeyPath<TaskDraft, Value>, _ current: Value) -> Value {
            before[keyPath: field] == draft[keyPath: field] ? current : draft[keyPath: field]
        }
        // The date and its all-day flag are one choice.
        let keepsDue = before.deadline == draft.deadline && before.isDueAllDay == draft.isDueAllDay
        let isDueAllDay = keepsDue ? latest.isDueAllDay : draft.isDueAllDay
        var reminder = merged(\.reminder, latest.reminder)
        // A reminder chosen for a timed date does not fit an all-day date set elsewhere, and the reverse.
        if keepsDue, let chosen = reminder, !TaskReminder.options(allDay: isDueAllDay).contains(chosen) {
            reminder = latest.reminder
        }
        updateTask(
            taskID,
            title: merged(\.title, latest.title),
            importanceScore: merged(\.importanceScore, latest.importanceScore),
            deadline: keepsDue ? latest.deadline : draft.deadline,
            userOverrideMinutes: merged(\.userOverrideMinutes, latest.userOverrideMinutes),
            isDueAllDay: isDueAllDay,
            reminder: reminder,
            notes: merged(\.notes, latest.notes ?? ""),
            repeatRule: merged(\.repeatRule, latest.recurrence?.rule ?? TaskRepeatRule(.never)),
            calendar: calendar,
            steps: latest.steps.applyingStepEdits(from: opened.steps, to: draft.steps)
        )
    }

    /// Saves the queue item editor by the same rule.
    public func updateQueueItem(
        _ itemID: UUID, in queueID: UUID, from opened: QueueItem, title: String, notes: String, steps: [TaskStep]
    ) {
        guard let latest = queues.first(where: { $0.id == queueID })?.items.first(where: { $0.id == itemID }) else { return }
        updateQueueItem(
            itemID, in: queueID,
            title: title == opened.title ? latest.title : title,
            notes: notes == opened.notes ?? "" ? latest.notes ?? "" : notes,
            steps: latest.steps.applyingStepEdits(from: opened.steps, to: steps)
        )
    }
}
