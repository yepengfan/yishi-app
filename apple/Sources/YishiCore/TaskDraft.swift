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

    /// A new task before anything is typed or chosen.
    public static let empty = TaskDraft(
        title: "", importanceScore: TaskImportancePreset.important.score, deadline: nil, isDueAllDay: false, reminder: nil,
        userOverrideMinutes: nil, notes: "", repeatRule: TaskRepeatRule(.never), steps: []
    )

    /// The time picker has whole minutes. A day without a time gets 18:00.
    public static func dueDate(day: Date, time: Date?, calendar: Calendar) -> Date? {
        let time = time.map { calendar.dateComponents([.hour, .minute], from: $0) }
        return calendar.date(bySettingHour: time?.hour ?? 18, minute: time?.minute ?? 0, second: 0, of: day)
    }

    public static func singleLine(_ title: String) -> String {
        title.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The queue item fields an editor shows.
public struct QueueItemDraft: Equatable, Sendable {
    public var title: String
    public var notes: String
    public var steps: [TaskStep]

    public init(title: String, notes: String, steps: [TaskStep]) {
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = notes
        self.steps = steps
    }

    public init(_ item: QueueItem) {
        self.init(title: item.title, notes: item.notes ?? "", steps: item.steps)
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
    public func updateQueueItem(in queueID: UUID, from opened: QueueItem, to draft: QueueItemDraft) {
        guard let queue = queues.first(where: { $0.id == queueID }),
              let latest = queue.items.first(where: { $0.id == opened.id }) else { return }
        let before = QueueItemDraft(opened)
        updateQueueItem(
            opened.id, in: queueID,
            title: draft.title == before.title ? latest.title : draft.title,
            notes: draft.notes == before.notes ? latest.notes ?? "" : draft.notes,
            steps: latest.steps.applyingStepEdits(from: opened.steps, to: draft.steps)
        )
    }
}
