import Foundation

/// A deleted task, queue item or recorded session that can still be put back.
public struct DeletionUndoNotice: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let target: Target
    public let title: String
    public let deletedAt: Date

    public enum Target: Equatable, Sendable {
        case item(TimerTarget)
        case session(UUID)
    }

    /// When the deletion becomes final.
    public var expiresAt: Date { deletedAt.addingTimeInterval(CompletedTaskUndoNotice.defaultDisplayDuration) }
}

/// The deleted record while its deletion can be undone.
///
/// The store keeps the record in its place, marked with its target. Sync therefore sends the deletion only once it is
/// final. A sent deletion wins against every other version, so an undo after it could not reach the other devices.
struct HeldDeletion: Equatable {
    enum Record: Equatable {
        case task(TaskItem)
        case queueItem(QueueItem, queueID: UUID)
        case session(FocusSession)
    }

    let notice: DeletionUndoNotice
    var record: Record
    var index: Int
    let wasSelected: Bool
}

extension PomodoroEngine {
    public var pendingDeletion: DeletionUndoNotice? { heldDeletion?.notice }

    public func deleteTask(_ taskID: UUID) {
        guard activeSession?.taskID != taskID, let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let task = tasks.remove(at: index)
        hold(.task(task), .item(.task(taskID)), title: task.title, at: index, wasSelected: selectedTaskID == taskID)
        if inspectedTaskID == taskID { inspectedTaskID = nil }
        pendingUndoCompletion = nil
        pendingRestore = nil
        if selectedTaskID == taskID {
            selectedTaskID = nextTaskEvaluation()?.task.id ?? tasks.first(where: { !$0.isCompleted })?.id
        }
        discardUnavailableBreak()
        persist()
    }

    public func deleteQueueItem(_ itemID: UUID, in queueID: UUID) {
        guard activeSession?.queueItemID != itemID,
              let queue = queues.firstIndex(where: { $0.id == queueID }),
              let index = queues[queue].items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = queues[queue].items.remove(at: index)
        let wasSelected = selectedQueueID == queueID && selectedQueueItemID == itemID
        hold(
            .queueItem(item, queueID: queueID), .item(.queueItem(queueID: queueID, itemID: itemID)),
            title: item.title, at: index, wasSelected: wasSelected
        )
        if wasSelected {
            selectedQueueItemID = queues[queue].headItem?.id
            if selectedQueueItemID == nil { selectedQueueID = nil }
        }
        pendingQueueItemUndo = nil
        discardUnavailableBreak()
        persist()
    }

    /// Puts the deleted record back in its place. Every other device keeps it, because the deletion was never sent.
    public func undoDeletion() {
        guard let held = heldDeletion, currentDate < held.notice.expiresAt else { return }
        heldDeletion = nil
        var snapshot = FocusStoreSnapshot(tasks: tasks, queues: queues, sessions: sessions)
        snapshot.insert(held)
        tasks = snapshot.tasks
        queues = snapshot.queues
        sessions = snapshot.sessions
        if held.wasSelected, activeSession == nil, timerDraft == nil {
            switch held.notice.target {
            case .item(.task(let id)): selectedTaskID = id
            case .item(.queueItem(let queueID, let itemID)): (selectedQueueID, selectedQueueItemID) = (queueID, itemID)
            case .session: break
            }
        }
        persist()
    }

    /// Makes the deletion final, for example when the app leaves the screen.
    public func finishDeletion() {
        guard heldDeletion != nil else { return }
        heldDeletion = nil
        persist()
    }

    /// Ends the time in which an action can be undone.
    public func finishUndo(id: UUID) {
        if heldDeletion?.notice.id == id { finishDeletion() }
        dismissPendingUndoCompletion(id: id)
        if pendingRestore?.id == id { pendingRestore = nil }
        if pendingSessionChange?.id == id { pendingSessionChange = nil }
        dismissPendingQueueItemUndo(id: id)
    }

    func finishExpiredDeletion(at now: Date) {
        if let held = heldDeletion, now >= held.notice.expiresAt { finishDeletion() }
    }

    /// Takes a record whose deletion can still be undone out of a reloaded snapshot, with the changes it got meanwhile.
    func refreshHeldDeletion(from snapshot: inout FocusStoreSnapshot) {
        guard var held = heldDeletion else { return }
        guard let found = snapshot.take(held.notice.target) else {
            heldDeletion = nil
            return
        }
        held.record = found.record
        held.index = found.index
        heldDeletion = held
    }

    func hold(
        _ record: HeldDeletion.Record, _ target: DeletionUndoNotice.Target, title: String, at index: Int, wasSelected: Bool
    ) {
        pendingSessionChange = nil
        // Replacing an earlier one makes that deletion final with the next save.
        heldDeletion = HeldDeletion(
            notice: DeletionUndoNotice(id: UUID(), target: target, title: title, deletedAt: currentDate),
            record: record, index: index, wasSelected: wasSelected
        )
    }
}

extension FocusStoreSnapshot {
    mutating func insert(_ held: HeldDeletion) {
        switch held.record {
        case .task(let task):
            tasks.insert(task, at: min(held.index, tasks.count))
        case .queueItem(let item, let queueID):
            guard let queue = queues.firstIndex(where: { $0.id == queueID }) else { return }
            queues[queue].items.insert(item, at: min(held.index, queues[queue].items.count))
        case .session(let session):
            sessions.insert(session, at: min(held.index, sessions.count))
            addQueueTime(session.actualSeconds, of: session)
        }
    }

    mutating func take(_ target: DeletionUndoNotice.Target) -> (record: HeldDeletion.Record, index: Int)? {
        switch target {
        case .item(.task(let id)):
            guard let index = tasks.firstIndex(where: { $0.id == id }) else { return nil }
            return (.task(tasks.remove(at: index)), index)
        case .item(.queueItem(let queueID, let itemID)):
            guard let queue = queues.firstIndex(where: { $0.id == queueID }),
                  let index = queues[queue].items.firstIndex(where: { $0.id == itemID }) else { return nil }
            return (.queueItem(queues[queue].items.remove(at: index), queueID: queueID), index)
        case .session(let id):
            guard let index = sessions.firstIndex(where: { $0.id == id }) else { return nil }
            let session = sessions.remove(at: index)
            addQueueTime(-session.actualSeconds, of: session)
            return (.session(session), index)
        }
    }

    /// The app closed before a deletion was final. Nobody can undo it any more, so it happens now.
    mutating func finishDeletion() -> Bool {
        guard let target = deletionInUndo.map(DeletionUndoNotice.Target.item)
            ?? sessionDeletionInUndo.map(DeletionUndoNotice.Target.session) else { return false }
        deletionInUndo = nil
        sessionDeletionInUndo = nil
        _ = take(target)
        return true
    }
}
