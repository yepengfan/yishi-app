import Foundation

/// Loading, saving and the state of the data file.
extension PomodoroEngine {
    /// Hides the message about data that could not be read. A later recovery shows a new one.
    public func acknowledgeRecovery() {
        store.acknowledgeRecovery()
        updateStorageStatus()
    }

    /// Reports the state now and after each change.
    public func observeStorageStatus(_ onChange: @escaping (FocusStorageStatus) -> Void) {
        storageChanged = onChange
        onChange(storageStatus)
    }

    /// Opens a data file that was closed before. Until it returns true the engine takes no change.
    @discardableResult
    public func openStorage() -> Bool {
        guard !storageStatus.isReady else { return true }
        store.reopen()
        guard store.status.isReady else { return false }
        closedFileRetriesBegan = nil
        updateStorageStatus()
        restoreFromStore()
        return true
    }

    /// Repeats what failed: opening the file, or saving it.
    ///
    /// A file can be closed because the device is locked, so it is only given up while a person has the app open
    /// on an unlocked device and a few seconds of retries did not help.
    public func retryStorage(isAppActive: Bool, isDeviceUnlocked: Bool, patience: TimeInterval = 3) {
        guard !openStorage() else {
            if storageStatus.saveFailure != nil { persist() }
            return
        }
        guard isAppActive, isDeviceUnlocked else {
            closedFileRetriesBegan = nil
            return
        }
        let began = closedFileRetriesBegan ?? currentDate
        closedFileRetriesBegan = began
        guard currentDate.timeIntervalSince(began) >= patience else { return }
        store.setAsideClosedFile()
        openStorage()
        updateStorageStatus()
    }

    /// Reloads durable entities after an external store update, preserving transient timer state.
    public func reloadStoredEntities() throws {
        guard storageStatus.isReady, var snapshot = try store.load() else { return }
        updateStorageStatus()
        refreshHeldDeletion(from: &snapshot)
        tasks = snapshot.tasks
        queues = snapshot.queues
        sessions = snapshot.sessions
        let discardedBreak = discardUnavailableBreak()
        let repaired = repairLegacyCompletions()
        reconcileLocalSelection()
        if repaired || discardedBreak {
            persist()
        } else {
            publishTaskWidgetSnapshot()
        }
    }

    func persist() {
        guard storageStatus.isReady else {
            // Nothing that happens before the file is open may stay, or loading it would drop the change unseen.
            apply(FocusStoreSnapshot())
            return
        }
        var snapshot = FocusStoreSnapshot(
            tasks: tasks,
            queues: queues,
            sessions: sessions,
            selectedTaskID: selectedTaskID,
            selectedQueueID: selectedQueueID,
            selectedQueueItemID: selectedQueueItemID,
            selectedPresetMinutes: storedDurationMinutes,
            hiddenCalendarIDs: hiddenCalendarIDs
        )
        if let heldDeletion {
            snapshot.insert(heldDeletion)
            switch heldDeletion.notice.target {
            case .item(let target): snapshot.deletionInUndo = target
            case .session(let id): snapshot.sessionDeletionInUndo = id
            }
        }
        if let activeSession {
            snapshot.timer = .active(activeSession, phase: phase, settings: runningSettings)
        } else if let breakContext {
            snapshot.timer = .rest(breakContext, phase: phase)
        }
        do {
            try store.save(snapshot)
            updateStorageStatus()
            publishTaskWidgetSnapshot()
        } catch {
            updateStorageStatus(after: error)
        }
    }

    func publishTaskWidgetSnapshot() {
        // A widget keeps showing the last tasks while the file is closed.
        guard storageStatus.isReady else { return }
        taskWidgetChanged?(taskWidgetSnapshot())
    }

    func restoreFromStore() {
        var snapshot: FocusStoreSnapshot?
        do {
            snapshot = try store.load()
        } catch {
            snapshot = nil
            updateStorageStatus(after: error)
        }
        let finishedDeletion = snapshot?.finishDeletion() == true
        apply(snapshot ?? FocusStoreSnapshot())
        guard storageStatus.isReady else { return }
        if repairLegacyCompletions() || finishedDeletion { persist() }
        tick()
        if discardUnavailableBreak() { persist() }
        if mindfulBreakRecorder != nil { recoverMindfulBreaks() }
        publishTaskWidgetSnapshot()
    }

    private func apply(_ snapshot: FocusStoreSnapshot) {
        tasks = snapshot.tasks
        queues = snapshot.queues
        sessions = snapshot.sessions
        inspectedTaskID = nil
        pendingUndoCompletion = nil
        pendingRestore = nil
        pendingStepUndo = nil
        pendingQueueItemUndo = nil
        heldDeletion = nil
        pendingSessionChange = nil
        timerDraft = nil
        hiddenCalendarIDs = snapshot.hiddenCalendarIDs
        storedDurationMinutes = Self.clampedFocusDurationMinutes(snapshot.selectedPresetMinutes)
        selectedPreset = FocusPreset(rawValue: storedDurationMinutes) ?? .classic
        selectedQueueID = nil
        selectedQueueItemID = nil
        restoreSelectedQueue(from: snapshot)
        if let stored = snapshot.selectedTaskID, snapshot.tasks.contains(where: { $0.id == stored && !$0.isCompleted }) {
            selectedTaskID = stored
        } else {
            selectedTaskID = snapshot.tasks.first(where: { !$0.isCompleted })?.id
        }
        activeSession = nil
        breakContext = nil
        phase = .ready
        restoreTimer(from: snapshot.timer)
    }

    /// After a recovery the next occurrence of a task can be missing only here. A new one would then
    /// replace the real one on every device.
    private func repairLegacyCompletions() -> Bool {
        !storageStatus.recoveredThisLaunch && reconcileLegacyRecurringCompletions()
    }

    private func updateStorageStatus(after error: (any Error)? = nil) {
        var status = store.status
        if let error, status.isReady, status.saveFailure == nil {
            status.saveFailure = FocusStorageFailure(error, at: storageStatus.saveFailure?.date ?? currentDate)
        }
        guard status != storageStatus else { return }
        storageStatus = status
        storageChanged?(status)
    }

    private func reconcileLocalSelection() {
        if !tasks.contains(where: { $0.id == selectedTaskID && !$0.isCompleted }), activeSession == nil {
            selectedTaskID = tasks.first(where: { !$0.isCompleted })?.id
        }
        if !tasks.contains(where: { $0.id == inspectedTaskID && !$0.isCompleted }) {
            inspectedTaskID = nil
        }
        if let notice = pendingUndoCompletion, !tasks.contains(where: { $0.id == notice.taskID && $0.isCompleted }) {
            pendingUndoCompletion = nil
        }
        if let notice = pendingQueueItemUndo,
           !queues.contains(where: { queue in
               queue.id == notice.queueID && queue.items.contains { $0.id == notice.itemID && $0.isCompleted }
           }) {
            pendingQueueItemUndo = nil
        }
        // The undo would otherwise replace a change from another device.
        if let notice = pendingSessionChange, !sessions.contains(where: notice.session.hasSameTime) { pendingSessionChange = nil }
        guard activeSession == nil, let queueID = selectedQueueID else { return }
        let queue = queues.first { $0.id == queueID }
        if queue?.openItems.contains(where: { $0.id == selectedQueueItemID }) != true {
            selectedQueueItemID = queue?.headItem?.id
            if selectedQueueItemID == nil { selectedQueueID = nil }
        }
    }
}
