import Foundation

/// Budgeted queue CRUD, item management, undo restoration, and queue-bound Pomodoro helpers.
extension PomodoroEngine {
    public var selectedQueue: BudgetedQueue? {
        guard let selectedQueueID else { return nil }
        return queues.first(where: { $0.id == selectedQueueID })
    }

    /// Resolves the active focus target (active session target takes precedence over idle selection).
    public var currentFocusTarget: FocusTarget? {
        if let draft = timerDraft {
            return resolveTimerTarget(draft.target)
        }
        if let active = activeSession {
            if let qID = active.queueID,
               let itemID = active.queueItemID,
               let queue = queues.first(where: { $0.id == qID }),
               let item = queue.items.first(where: { $0.id == itemID }) {
                return .queueItem(queue: queue, item: item)
            }
            if let task = tasks.first(where: { $0.id == active.taskID }) {
                return .task(task)
            }
            return nil
        }

        if let target = breakContext?.target { return resolveTimerTarget(target) }

        if let qID = selectedQueueID,
           let queue = queues.first(where: { $0.id == qID }) {
            if let itemID = selectedQueueItemID,
               let item = queue.items.first(where: { $0.id == itemID && !$0.isCompleted }) {
                return .queueItem(queue: queue, item: item)
            }
            if let head = queue.headItem {
                return .queueItem(queue: queue, item: head)
            }
        }

        if let task = selectedTask, !task.isCompleted {
            return .task(task)
        }
        return nil
    }

    public var canStartFocus: Bool {
        currentFocusTarget != nil || tasks.contains(where: { !$0.isCompleted })
    }

    public func queueEvaluations(
        at now: Date? = nil,
        calendar: Calendar = .current
    ) -> [BudgetedQueueEvaluation] {
        BudgetedQueueEngine.evaluateAll(
            queues: queues,
            sessions: sessions,
            now: now ?? currentDate,
            calendar: calendar
        )
    }

    public func queueEvaluation(
        for queueID: UUID,
        at now: Date? = nil,
        calendar: Calendar = .current
    ) -> BudgetedQueueEvaluation? {
        guard let queue = queues.first(where: { $0.id == queueID }) else { return nil }
        return BudgetedQueueEngine.evaluate(
            queue: queue,
            sessions: sessions,
            now: now ?? currentDate,
            calendar: calendar
        )
    }

    public func queueSections(
        at now: Date? = nil,
        calendar: Calendar = .current
    ) -> [BudgetedQueueSection] {
        BudgetedQueueEngine.sections(
            from: queueEvaluations(at: now, calendar: calendar)
        )
    }

    public func weeklyQueueSummary(
        at now: Date? = nil,
        calendar: Calendar = .current
    ) -> WeeklyQueueBudgetSummary {
        BudgetedQueueEngine.weeklySummary(
            from: queueEvaluations(at: now, calendar: calendar)
        )
    }

    public func planningQueueCandidates(
        at now: Date? = nil,
        todayFreeMinutes: Int? = nil,
        maxCount: Int = 2,
        calendar: Calendar = .current
    ) -> [QueuePlanningCandidate] {
        BudgetedQueueEngine.planningCandidates(
            from: queueEvaluations(at: now, calendar: calendar),
            todayFreeMinutes: todayFreeMinutes,
            maxCount: maxCount
        )
    }

    // MARK: - Queue CRUD

    @discardableResult
    public func addQueue(
        name: String,
        cadence: BudgetCadence,
        accent: QueueAccentToken = .terracotta,
        firstItemTitle: String? = nil
    ) -> BudgetedQueue? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return nil }

        let now = currentDate
        var items: [QueueItem] = []
        if let firstTitle = firstItemTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !firstTitle.isEmpty {
            items.append(QueueItem(title: firstTitle, createdAt: now))
        }

        let queue = BudgetedQueue(
            name: trimmedName,
            cadence: cadence,
            accent: accent,
            items: items,
            createdAt: now
        )
        queues.append(queue)
        persist()
        return queue
    }

    public func updateQueue(
        _ queueID: UUID,
        name: String? = nil,
        cadence: BudgetCadence? = nil,
        accent: QueueAccentToken? = nil
    ) {
        guard let index = queues.firstIndex(where: { $0.id == queueID }) else { return }
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                queues[index].name = trimmed
                if var active = activeSession, active.queueID == queueID {
                    active.queueName = trimmed
                    activeSession = active
                }
            }
        }
        if let cadence {
            queues[index].cadence = cadence
        }
        if let accent {
            queues[index].accent = accent
        }
        persist()
    }

    public func deleteQueue(_ queueID: UUID) {
        guard activeSession?.queueID != queueID else { return }
        queues.removeAll { $0.id == queueID }
        if selectedQueueID == queueID {
            selectedQueueID = nil
            selectedQueueItemID = nil
        }
        if pendingQueueItemUndo?.queueID == queueID {
            pendingQueueItemUndo = nil
        }
        discardUnavailableBreak()
        persist()
    }

    // MARK: - Queue Item Mutations

    public func updateQueueItem(_ itemID: UUID, in queueID: UUID, title: String, notes: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty,
              let queueIndex = queues.firstIndex(where: { $0.id == queueID }),
              let itemIndex = queues[queueIndex].items.firstIndex(where: { $0.id == itemID }) else { return }
        let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        queues[queueIndex].items[itemIndex].title = title
        queues[queueIndex].items[itemIndex].notes = notes.isEmpty ? nil : notes
        if var active = activeSession, active.queueID == queueID, active.queueItemID == itemID {
            active.taskTitle = title
            activeSession = active
        }
        persist()
    }

    @discardableResult
    public func appendQueueItem(
        to queueID: UUID,
        title: String,
        notes: String? = nil
    ) -> QueueItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = queues.firstIndex(where: { $0.id == queueID }) else {
            return nil
        }
        let item = QueueItem(title: trimmed, notes: notes, createdAt: currentDate)
        queues[index].items.append(item)
        persist()
        return item
    }

    public func moveOpenQueueItems(
        in queueID: UUID,
        fromOffsets source: IndexSet,
        toOffset destination: Int
    ) {
        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }) else { return }
        var open = queues[qIdx].items.filter { !$0.isCompleted }
        let completed = queues[qIdx].items.filter(\.isCompleted)
        open = Self.reordered(open, fromOffsets: source, toOffset: destination)
        queues[qIdx].items = open + completed
        if selectedQueueID == queueID && activeSession == nil {
            selectedQueueItemID = queues[qIdx].headItem?.id
        }
        persist()
    }

    public func moveOpenQueueItem(in queueID: UUID, itemID: UUID, by offset: Int) {
        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }) else { return }
        let open = queues[qIdx].items.filter { !$0.isCompleted }
        guard let currentIdx = open.firstIndex(where: { $0.id == itemID }) else { return }
        let targetIdx = currentIdx + offset
        guard targetIdx >= 0 && targetIdx < open.count else { return }
        let destination = offset > 0 ? targetIdx + 1 : targetIdx
        moveOpenQueueItems(in: queueID, fromOffsets: IndexSet(integer: currentIdx), toOffset: destination)
    }

    public func deleteQueueItem(_ itemID: UUID, in queueID: UUID) {
        guard activeSession?.queueItemID != itemID,
              let qIdx = queues.firstIndex(where: { $0.id == queueID }) else {
            return
        }
        queues[qIdx].items.removeAll { $0.id == itemID }
        if selectedQueueID == queueID && selectedQueueItemID == itemID {
            selectedQueueItemID = queues[qIdx].headItem?.id
            if selectedQueueItemID == nil {
                selectedQueueID = nil
            }
        }
        if pendingQueueItemUndo?.itemID == itemID {
            pendingQueueItemUndo = nil
        }
        discardUnavailableBreak()
        persist()
    }

    @discardableResult
    public func completeQueueHeadItem(in queueID: UUID) -> QueueItem? {
        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }),
              let head = queues[qIdx].headItem else {
            return nil
        }
        return completeQueueItem(head.id, in: queueID)
    }

    @discardableResult
    public func completeQueueItem(_ itemID: UUID, in queueID: UUID) -> QueueItem? {
        if activeSession?.queueID == queueID && activeSession?.queueItemID == itemID {
            _ = finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
            return queues
                .first(where: { $0.id == queueID })?
                .items
                .first(where: { $0.id == itemID })
        }

        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }),
              let iIdx = queues[qIdx].items.firstIndex(where: { $0.id == itemID && !$0.isCompleted }) else {
            return nil
        }
        let openIndex = queues[qIdx].items.prefix(iIdx).filter { !$0.isCompleted }.count
        let wasSelected = selectedQueueID == queueID &&
            (selectedQueueItemID == itemID || selectedQueueItemID == nil)
        let now = currentDate
        queues[qIdx].items[iIdx].isCompleted = true
        queues[qIdx].items[iIdx].completedAt = now
        let completed = queues[qIdx].items[iIdx]

        pendingQueueItemUndo = CompletedQueueItemUndoNotice(
            queueID: queueID,
            queueName: queues[qIdx].name,
            itemID: completed.id,
            itemTitle: completed.title,
            previousIndex: openIndex,
            wasSelectedForFocus: wasSelected,
            completedAt: now
        )

        if selectedQueueID == queueID && selectedQueueItemID == itemID && activeSession == nil {
            if let nextHead = queues[qIdx].headItem {
                selectedQueueItemID = nextHead.id
            } else {
                selectedQueueID = nil
                selectedQueueItemID = nil
            }
        }

        discardUnavailableBreak()
        persist()
        return completed
    }

    @discardableResult
    public func restoreQueueItem(
        _ itemID: UUID,
        in queueID: UUID,
        atOpenIndex targetOpenIndex: Int? = nil,
        restoreFocusSelection: Bool = false
    ) -> QueueItem? {
        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }),
              let existingIdx = queues[qIdx].items.firstIndex(where: { $0.id == itemID && $0.isCompleted }) else {
            return nil
        }

        var item = queues[qIdx].items.remove(at: existingIdx)
        item.isCompleted = false
        item.completedAt = nil

        var open = queues[qIdx].items.filter { !$0.isCompleted }
        let completed = queues[qIdx].items.filter(\.isCompleted)
        if let targetOpenIndex {
            let clamped = min(open.count, max(0, targetOpenIndex))
            open.insert(item, at: clamped)
        } else {
            open.append(item)
        }
        queues[qIdx].items = open + completed

        if activeSession == nil {
            if restoreFocusSelection {
                selectedQueueID = queueID
                selectedQueueItemID = queues[qIdx].headItem?.id
            } else if selectedQueueID == queueID && queues[qIdx].headItem?.id == itemID {
                selectedQueueItemID = itemID
            }
        }

        if pendingQueueItemUndo?.itemID == itemID {
            pendingQueueItemUndo = nil
        }
        persist()
        return item
    }

    @discardableResult
    public func undoPendingQueueItemCompletion() -> QueueItem? {
        guard let notice = pendingQueueItemUndo else { return nil }
        return restoreQueueItem(
            notice.itemID,
            in: notice.queueID,
            atOpenIndex: notice.previousIndex,
            restoreFocusSelection: notice.wasSelectedForFocus
        )
    }

    public func activeQueueItemUndo(at now: Date? = nil) -> CompletedQueueItemUndoNotice? {
        guard let notice = pendingQueueItemUndo else { return nil }
        return notice.isExpired(at: now ?? currentDate) ? nil : notice
    }

    public func purgeExpiredQueueItemUndo(at now: Date? = nil) {
        guard let notice = pendingQueueItemUndo else { return }
        if notice.isExpired(at: now ?? currentDate) {
            pendingQueueItemUndo = nil
        }
    }

    public func dismissPendingQueueItemUndo(id: UUID? = nil) {
        guard let current = pendingQueueItemUndo else { return }
        if id == nil || current.id == id {
            pendingQueueItemUndo = nil
        }
    }

    // MARK: - Queue Focus Launch

    public func selectQueueHead(queueID: UUID) {
        guard let queue = queues.first(where: { $0.id == queueID }),
              let head = queue.headItem else {
            return
        }
        selectedQueueID = queue.id
        selectedQueueItemID = head.id
        persist()
    }

    public func launchFocus(onQueueID queueID: UUID) {
        guard let queue = queues.first(where: { $0.id == queueID }),
              let head = queue.headItem else {
            return
        }
        tick(at: currentDate)

        if let active = activeSession {
            if active.queueID == queue.id && active.queueItemID == head.id {
                if phase == .paused {
                    resumeFocus()
                }
                return
            }
            let elapsed = active.elapsedActiveSeconds(at: currentDate)
            let outcome: SessionOutcome = elapsed >= active.plannedSeconds ? .completed : .interrupted
            _ = finishSession(outcome: outcome, markTaskCompleted: false, startBreak: false)
        }

        if breakContext != nil { discardBreak() }
        selectedQueueID = queue.id
        selectedQueueItemID = head.id
        startFocus()
    }

    func restoreSelectedQueue(from snapshot: FocusStoreSnapshot) {
        if let storedQueueID = snapshot.selectedQueueID,
           let queue = snapshot.queues.first(where: { $0.id == storedQueueID }),
           let storedItemID = snapshot.selectedQueueItemID,
           queue.items.contains(where: { $0.id == storedItemID && !$0.isCompleted }) {
            selectedQueueID = storedQueueID
            selectedQueueItemID = storedItemID
        }
    }

    func startQueueFocusIfSelected(at now: Date) -> Bool {
        guard let qID = selectedQueueID,
              let queue = queues.first(where: { $0.id == qID }) else {
            return false
        }
        let candidate = selectedQueueItemID
            .flatMap { id in queue.items.first(where: { $0.id == id && !$0.isCompleted }) }
            ?? queue.headItem
        guard let item = candidate else {
            selectedQueueID = nil
            selectedQueueItemID = nil
            return false
        }
        selectedQueueItemID = item.id
        breakContext = nil
        activeSession = ActiveSessionContext(
            taskID: item.id,
            taskTitle: item.title,
            queueID: queue.id,
            queueItemID: item.id,
            queueName: queue.name,
            startedAt: now,
            plannedSeconds: selectedDurationSeconds,
            accumulatedActiveSeconds: 0,
            lastResumedAt: now
        )
        phase = .focusing
        syncMindfulBreakTracking()
        persist()
        return true
    }

    /// Accumulates elapsed seconds onto a queue item when its Pomodoro session finishes.
    func applyQueueSessionCompletion(
        queueID: UUID,
        itemID: UUID,
        actualSeconds: TimeInterval,
        markItemCompleted: Bool
    ) {
        guard let qIdx = queues.firstIndex(where: { $0.id == queueID }),
              let iIdx = queues[qIdx].items.firstIndex(where: { $0.id == itemID }) else {
            return
        }
        queues[qIdx].items[iIdx].spentSeconds += max(0, actualSeconds)

        if markItemCompleted && !queues[qIdx].items[iIdx].isCompleted {
            let openIndex = queues[qIdx].items.prefix(iIdx).filter { !$0.isCompleted }.count
            let now = currentDate
            queues[qIdx].items[iIdx].isCompleted = true
            queues[qIdx].items[iIdx].completedAt = now
            pendingQueueItemUndo = CompletedQueueItemUndoNotice(
                queueID: queueID,
                queueName: queues[qIdx].name,
                itemID: itemID,
                itemTitle: queues[qIdx].items[iIdx].title,
                previousIndex: openIndex,
                wasSelectedForFocus: true,
                completedAt: now
            )
            if let nextHead = queues[qIdx].headItem {
                selectedQueueID = queueID
                selectedQueueItemID = nextHead.id
            } else {
                selectedQueueID = nil
                selectedQueueItemID = nil
            }
        } else if queues[qIdx].items[iIdx].isCompleted && selectedQueueID == queueID {
            if let nextHead = queues[qIdx].headItem {
                selectedQueueItemID = nextHead.id
            } else {
                selectedQueueID = nil
                selectedQueueItemID = nil
            }
        }
    }

    private static func reordered<T>(
        _ array: [T],
        fromOffsets source: IndexSet,
        toOffset destination: Int
    ) -> [T] {
        var result = array
        let moving = source.sorted().compactMap { idx -> T? in
            guard idx >= 0 && idx < result.count else { return nil }
            return result[idx]
        }
        let adjustedDestination = destination - source.count(where: { $0 < destination })
        for idx in source.sorted(by: >) where idx >= 0 && idx < result.count {
            result.remove(at: idx)
        }
        let insertIndex = min(result.count, max(0, adjustedDestination))
        result.insert(contentsOf: moving, at: insertIndex)
        return result
    }
}
