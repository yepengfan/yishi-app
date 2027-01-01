import Foundation

extension PomodoroEngine {
    func setRecurrence(
        on task: inout TaskItem, rule: TaskRepeatRule?, calendar: Calendar, previous: TaskItem? = nil
    ) {
        guard let rule, rule.preset != .never, !task.isCompleted else {
            task.recurrence = nil
            return
        }
        let deadline = task.deadline ?? TaskItem.encodedAllDayDeadline(for: currentDate, calendar: calendar)
        if task.deadline == nil {
            task.deadline = deadline
            task.isDueAllDay = true
        }
        if var schedule = previous?.recurrence, previous?.deadline == deadline,
           previous?.isDueAllDay == task.isDueAllDay, schedule.rule.hasSamePattern(as: rule) {
            schedule.rule = rule
            task.recurrence = schedule
        } else {
            task.recurrence = TaskRecurrenceSchedule(
                rule: rule, anchor: deadline, calendar: calendar, allDay: task.isDueAllDay
            )
        }
        task.recurrenceSeriesID = task.recurrenceSeriesID ?? UUID()
    }

    func recordTaskCompletion(at index: Int, completedAt: Date) {
        tasks[index].isCompleted = true
        tasks[index].completedAt = completedAt
        let task = tasks[index]
        let successor = task.successor(completedAt: completedAt, deviceCalendar: deviceCalendar())
        tasks[index].recurrence = nil
        if let successor, !tasks.contains(where: { $0.id == successor.id }) {
            tasks.insert(successor, at: index + 1)
        }
        heldDeletion = nil
        pendingSessionChange = nil
        pendingRestore = nil
        pendingMove = nil
        let notice = CompletedTaskUndoNotice(
            taskID: task.id, taskTitle: task.title, completedAt: completedAt,
            recurrence: task.recurrence, successor: successor
        )
        pendingUndoCompletion = notice
        widgetCompletions.add(notice)
    }

    /// Older builds keep the rule on completion. Use the recorded completion instant and the zone of the rule, so that
    /// every device gets the same date.
    func reconcileLegacyRecurringCompletions() -> Bool {
        let candidates = completedTasksSortedByRecency.filter { $0.recurrence != nil }
        var openSeries = Set(incompleteTasks.compactMap(\.recurrenceSeriesID))
        var ids = Set(tasks.map(\.id))
        for completed in candidates {
            guard let index = tasks.firstIndex(where: { $0.id == completed.id }) else { continue }
            tasks[index].recurrence = nil
            let seriesID = completed.recurrenceSeriesID ?? completed.id
            guard !openSeries.contains(seriesID),
                  let completedAt = completed.completedAt,
                  let successor = completed.successor(completedAt: completedAt, deviceCalendar: nil),
                  ids.insert(successor.id).inserted else { continue }
            tasks.append(successor)
            openSeries.insert(seriesID)
        }
        return !candidates.isEmpty
    }

    @discardableResult
    public func undoTaskCompletion() -> TaskItem? {
        activeUndoCompletion().flatMap(undoCompletion)
    }

    /// The app and the widgets take a completion back with the same steps.
    func undoCompletion(_ notice: CompletedTaskUndoNotice) -> TaskItem? {
        guard let index = tasks.firstIndex(where: { $0.id == notice.taskID && $0.isCompleted }) else { return nil }
        if let nextID = notice.nextTaskID, let next = tasks.first(where: { $0.id == nextID }) {
            guard !next.isCompleted, activeSession?.taskID != nextID, timerDraft?.target != .task(nextID),
                  !sessions.contains(where: { $0.taskID == nextID }) else { return nil }
        }
        tasks[index].isCompleted = false
        tasks[index].completedAt = nil
        tasks[index].recurrence = notice.recurrence
        let restored = tasks[index]
        tasks.removeAll { $0.id == notice.nextTaskID }
        if selectedTaskID == nil || selectedTaskID == notice.nextTaskID { selectedTaskID = restored.id }
        if pendingUndoCompletion?.id == notice.id { pendingUndoCompletion = nil }
        persist()
        return restored
    }

    /// The whole minutes of the last three completed occurrences, oldest first. Empty when none of them has any.
    public func previousOccurrenceMinutes(for task: TaskItem) -> [Int] {
        guard let seriesID = task.recurrenceSeriesID else { return [] }
        let occurrences = completedTasksSortedByRecency.filter {
            $0.id != task.id && $0.recurrenceSeriesID == seriesID
        }
        let minutes = occurrences.prefix(3).reversed().map { Int(actualMinutes(for: $0.id).rounded()) }
        return minutes.allSatisfy { $0 == 0 } ? [] : minutes
    }
}

extension TaskItem {
    func successor(completedAt: Date, deviceCalendar: Calendar?) -> TaskItem? {
        guard let recurrence, let deadline,
              let next = recurrence.next(
                  afterDeadline: deadline, completedAt: completedAt, deviceCalendar: deviceCalendar
              ) else { return nil }
        let nextID = successorID
        var following = recurrence
        following.plannedDate = nil
        return TaskItem(
            id: nextID, title: title, estimatedPomodoros: estimatedPomodoros, importanceScore: importanceScore,
            deadline: next, isDueAllDay: isDueAllDay, reminder: reminder, userOverrideMinutes: userOverrideMinutes,
            createdAt: completedAt, notes: notes, recurrence: following,
            recurrenceSeriesID: recurrenceSeriesID ?? id, recurrencePredecessorID: id,
            steps: steps.resetForNextOccurrence { Self.successorStepID($0, from: id, to: nextID) }
        )
    }

    /// Scope a step identity to the next occurrence so offline completions produce the same records.
    private static func successorStepID(_ stepID: UUID, from previousID: UUID, to nextID: UUID) -> UUID {
        let step = withUnsafeBytes(of: stepID.uuid, Array.init)
        let previous = withUnsafeBytes(of: previousID.uuid, Array.init)
        let next = withUnsafeBytes(of: nextID.uuid, Array.init)
        let bytes = step.indices.map { step[$0] ^ previous[$0] ^ next[$0] }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    /// Advance the first 48 random UUID bits modulo 2^48, keeping its version and variant.
    /// Each predecessor maps to a single successor, independently of the clock or device.
    private var successorID: UUID {
        // A newly started series has its own first successor, including when an old instance was restored.
        if recurrencePredecessorID == nil, let recurrenceSeriesID { return recurrenceSeriesID }
        let bytes = id.uuid
        let high = (UInt64(bytes.0) << 40) | (UInt64(bytes.1) << 32) | (UInt64(bytes.2) << 24)
        let low = (UInt64(bytes.3) << 16) | (UInt64(bytes.4) << 8) | UInt64(bytes.5)
        let next = high + low + 1
        return UUID(uuid: (
            UInt8(truncatingIfNeeded: next >> 40), UInt8(truncatingIfNeeded: next >> 32),
            UInt8(truncatingIfNeeded: next >> 24), UInt8(truncatingIfNeeded: next >> 16),
            UInt8(truncatingIfNeeded: next >> 8), UInt8(truncatingIfNeeded: next),
            bytes.6, bytes.7, bytes.8, bytes.9, bytes.10, bytes.11, bytes.12, bytes.13, bytes.14, bytes.15
        ))
    }
}
