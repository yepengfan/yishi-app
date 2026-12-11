import Foundation
import Observation

/// Transient notice emitted when a task is completed so the Planning UI can present a 3.5s Undo pill.
public struct CompletedTaskUndoNotice: Equatable, Identifiable, Sendable {
    public static let defaultDisplayDuration: TimeInterval = 3.5

    public let id: UUID
    public let taskID: UUID
    public let taskTitle: String
    public let completedAt: Date

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        completedAt: Date
    ) {
        self.id = id
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.completedAt = completedAt
    }

    public func remainingDisplaySeconds(
        at now: Date,
        duration: TimeInterval = Self.defaultDisplayDuration
    ) -> TimeInterval {
        let elapsed = max(0, now.timeIntervalSince(completedAt))
        return max(0, duration - elapsed)
    }

    public func isExpired(
        at now: Date,
        duration: TimeInterval = Self.defaultDisplayDuration
    ) -> Bool {
        remainingDisplaySeconds(at: now, duration: duration) <= 0
    }
}

/// Observable state machine driving focus sessions, flow overrun, breaks, and task effort.
@MainActor
@Observable
public final class PomodoroEngine {
    public nonisolated static let minFocusDurationMinutes: Int = 1
    public nonisolated static let maxFocusDurationMinutes: Int = 60

    public internal(set) var tasks: [TaskItem]
    public internal(set) var queues: [BudgetedQueue]
    public internal(set) var sessions: [FocusSession]
    public internal(set) var selectedTaskID: UUID?
    public internal(set) var selectedQueueID: UUID?
    public internal(set) var selectedQueueItemID: UUID?
    public internal(set) var inspectedTaskID: UUID?
    public internal(set) var pendingUndoCompletion: CompletedTaskUndoNotice?
    public internal(set) var pendingQueueItemUndo: CompletedQueueItemUndoNotice?
    public internal(set) var hiddenCalendarIDs: Set<String>
    public private(set) var selectedDurationMinutes: Int
    public private(set) var selectedPreset: FocusPreset
    public internal(set) var phase: PomodoroPhase
    public internal(set) var activeSession: ActiveSessionContext?
    public internal(set) var breakContext: BreakContext?
    public private(set) var lastPersistenceError: String?

    private let clock: any FocusClock
    private let store: any FocusStoreProtocol
    private let breakDurationSeconds: TimeInterval

    public init(
        clock: any FocusClock = SystemFocusClock(),
        store: any FocusStoreProtocol = LocalFocusStore(),
        breakDurationSeconds: TimeInterval = BreakContext.defaultDurationSeconds
    ) {
        self.clock = clock
        self.store = store
        self.breakDurationSeconds = max(1, breakDurationSeconds)
        self.phase = .ready
        self.activeSession = nil
        self.breakContext = nil
        self.lastPersistenceError = nil

        let loadedSnapshot: FocusStoreSnapshot?
        do {
            loadedSnapshot = try store.load()
        } catch {
            loadedSnapshot = nil
            self.lastPersistenceError = error.localizedDescription
        }

        let snapshot = loadedSnapshot ?? FocusStoreSnapshot()

        self.tasks = snapshot.tasks
        self.queues = snapshot.queues
        self.sessions = snapshot.sessions
        self.inspectedTaskID = nil
        self.pendingUndoCompletion = nil
        self.pendingQueueItemUndo = nil
        self.hiddenCalendarIDs = snapshot.hiddenCalendarIDs
        let clampedMinutes = Self.clampedFocusDurationMinutes(snapshot.selectedPresetMinutes)
        self.selectedDurationMinutes = clampedMinutes
        self.selectedPreset = FocusPreset(rawValue: clampedMinutes) ?? .classic
        self.selectedQueueID = nil
        self.selectedQueueItemID = nil
        restoreSelectedQueue(from: snapshot)

        if let storedSelectedID = snapshot.selectedTaskID,
           snapshot.tasks.contains(where: { $0.id == storedSelectedID && !$0.isCompleted }) {
            self.selectedTaskID = storedSelectedID
        } else {
            self.selectedTaskID = snapshot.tasks.first(where: { !$0.isCompleted })?.id
        }
    }

    // MARK: - Derived State

    public var selectedDurationSeconds: TimeInterval {
        TimeInterval(selectedDurationMinutes * 60)
    }

    public var currentDate: Date {
        clock.now()
    }

    public var selectedTask: TaskItem? {
        guard let selectedTaskID else { return nil }
        return tasks.first(where: { $0.id == selectedTaskID })
    }

    public var incompleteTasks: [TaskItem] {
        tasks.filter { !$0.isCompleted }
    }

    public var completedTasks: [TaskItem] {
        tasks.filter(\.isCompleted)
    }

    public var isFocusActive: Bool {
        switch phase {
        case .focusing, .paused, .overrun:
            return true
        case .ready, .breakTime:
            return false
        }
    }

    /// Computes the live phase at `now` without mutating state (safe during view rendering).
    public func effectivePhase(at now: Date) -> PomodoroPhase {
        switch phase {
        case .focusing:
            if let active = activeSession,
               active.elapsedActiveSeconds(at: now) >= active.plannedSeconds {
                return .overrun
            }
            return .focusing
        case .breakTime:
            if let breakContext, breakContext.remainingSeconds(at: now) <= 0 {
                return .ready
            }
            return .breakTime
        case .ready, .paused, .overrun:
            return phase
        }
    }

    /// Synchronizes stored phase with wall-clock transitions (focus -> overrun, break -> ready).
    public func tick(at now: Date? = nil) {
        let reference = now ?? clock.now()
        let computed = effectivePhase(at: reference)
        guard computed != phase else { return }

        if computed == .overrun {
            phase = .overrun
        } else if computed == .ready && phase == .breakTime {
            breakContext = nil
            phase = .ready
        }
    }

    public func elapsedFocusSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return 0 }
        return activeSession.elapsedActiveSeconds(at: now ?? clock.now())
    }

    public func remainingFocusSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return selectedDurationSeconds }
        return max(0, activeSession.plannedSeconds - activeSession.elapsedActiveSeconds(at: now ?? clock.now()))
    }

    public func overrunSeconds(at now: Date? = nil) -> TimeInterval {
        guard let activeSession else { return 0 }
        return max(0, activeSession.elapsedActiveSeconds(at: now ?? clock.now()) - activeSession.plannedSeconds)
    }

    /// Second-lap overrun progress (`0.0...1.0`) measured against the planned focus duration.
    public func overrunProgress(at now: Date? = nil) -> Double {
        guard let activeSession, activeSession.plannedSeconds > 0 else { return 0.0 }
        let overrun = overrunSeconds(at: now)
        guard overrun > 0 else { return 0.0 }
        return min(1.0, overrun / activeSession.plannedSeconds)
    }

    public func remainingBreakSeconds(at now: Date? = nil) -> TimeInterval {
        guard let breakContext else { return 0 }
        return breakContext.remainingSeconds(at: now ?? clock.now())
    }

    public func ringProgress(at now: Date? = nil) -> Double {
        let reference = now ?? clock.now()
        switch effectivePhase(at: reference) {
        case .ready:
            return 1.0
        case .focusing, .paused:
            guard let activeSession, activeSession.plannedSeconds > 0 else { return 1.0 }
            let remaining = remainingFocusSeconds(at: reference)
            return max(0.0, min(1.0, remaining / activeSession.plannedSeconds))
        case .overrun:
            return 1.0
        case .breakTime:
            guard let breakContext, breakContext.durationSeconds > 0 else { return 0.0 }
            let remaining = breakContext.remainingSeconds(at: reference)
            return max(0.0, min(1.0, remaining / breakContext.durationSeconds))
        }
    }

    public func displayTimeText(at now: Date? = nil) -> String {
        let reference = now ?? clock.now()
        switch effectivePhase(at: reference) {
        case .ready:
            return TimerFormatter.formatCountdown(remainingSeconds: selectedDurationSeconds)
        case .focusing, .paused:
            let elapsed = elapsedFocusSeconds(at: reference)
            if let activeSession, elapsed >= activeSession.plannedSeconds {
                return TimerFormatter.formatOverrun(overrunSeconds: elapsed - activeSession.plannedSeconds)
            }
            return TimerFormatter.formatCountdown(remainingSeconds: remainingFocusSeconds(at: reference))
        case .overrun:
            return TimerFormatter.formatOverrun(overrunSeconds: overrunSeconds(at: reference))
        case .breakTime:
            return TimerFormatter.formatCountdown(remainingSeconds: remainingBreakSeconds(at: reference))
        }
    }

    public func menuBarCompactTimeText(at now: Date? = nil) -> String? {
        let reference = now ?? clock.now()
        switch effectivePhase(at: reference) {
        case .ready:
            return nil
        case .focusing, .paused, .overrun, .breakTime:
            return displayTimeText(at: reference)
        }
    }

    public func ribbonSegments(at now: Date? = nil) -> [FocusRibbonSegment] {
        let reference = now ?? clock.now()
        return RollingFocusWindow.segments(
            from: sessions,
            activeSession: activeSession,
            endingAt: reference
        )
    }

    // MARK: - Persistence

    public func selectPreset(_ preset: FocusPreset) {
        guard phase == .ready else { return }
        selectedPreset = preset
        selectedDurationMinutes = preset.minutes
        persist()
    }

    public func selectDuration(minutes: Int) {
        guard phase == .ready else { return }
        let clamped = Self.clampedFocusDurationMinutes(minutes)
        guard clamped != selectedDurationMinutes else { return }
        selectedDurationMinutes = clamped
        if let matchingPreset = FocusPreset(rawValue: clamped) {
            selectedPreset = matchingPreset
        }
        persist()
    }

    public nonisolated static func clampedFocusDurationMinutes(_ minutes: Int) -> Int {
        min(maxFocusDurationMinutes, max(minFocusDurationMinutes, minutes))
    }

    public func selectTask(_ taskID: UUID) {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        selectedTaskID = task.id
        selectedQueueID = nil
        selectedQueueItemID = nil
        if var active = activeSession {
            active.taskID = task.id
            active.taskTitle = task.title
            active.queueID = nil
            active.queueItemID = nil
            active.queueName = nil
            activeSession = active
        }
        persist()
    }

    public func startFocus() {
        let now = clock.now()
        tick(at: now)
        guard phase == .ready || phase == .breakTime else { return }

        if startQueueFocusIfSelected(at: now) {
            return
        }

        let targetTask: TaskItem
        if let selected = selectedTask, !selected.isCompleted {
            targetTask = selected
        } else if let nextPlanned = nextTaskEvaluation(at: now)?.task {
            selectedTaskID = nextPlanned.id
            targetTask = nextPlanned
        } else if let firstOpen = tasks.first(where: { !$0.isCompleted }) {
            selectedTaskID = firstOpen.id
            targetTask = firstOpen
        } else {
            return
        }

        breakContext = nil
        activeSession = ActiveSessionContext(
            taskID: targetTask.id,
            taskTitle: targetTask.title,
            startedAt: now,
            plannedSeconds: selectedDurationSeconds,
            accumulatedActiveSeconds: 0,
            lastResumedAt: now
        )
        phase = .focusing
        persist()
    }

    public func pauseFocus() {
        let now = clock.now()
        tick(at: now)
        guard phase == .focusing || phase == .overrun, var active = activeSession else { return }
        active.accumulatedActiveSeconds = active.elapsedActiveSeconds(at: now)
        active.lastResumedAt = nil
        activeSession = active
        phase = .paused
    }

    public func resumeFocus() {
        let now = clock.now()
        guard phase == .paused, var active = activeSession else { return }
        active.lastResumedAt = now
        activeSession = active
        phase = active.accumulatedActiveSeconds >= active.plannedSeconds ? .overrun : .focusing
    }

    /// Logs the active session with the chosen outcome and transitions cleanly to the next state.
    @discardableResult
    public func finishSession(
        outcome: SessionOutcome,
        markTaskCompleted: Bool = false,
        startBreak: Bool = false,
        startNextFocus: Bool = false
    ) -> FocusSession? {
        let now = clock.now()
        guard let active = activeSession else { return nil }

        let actualSeconds = active.elapsedActiveSeconds(at: now)
        let endedAt = max(now, active.startedAt.addingTimeInterval(1))
        let recorded = FocusSession(
            id: active.sessionID,
            taskID: active.taskID,
            taskTitle: active.taskTitle,
            startedAt: active.startedAt,
            endedAt: endedAt,
            plannedSeconds: active.plannedSeconds,
            actualSeconds: actualSeconds,
            outcome: outcome,
            queueID: active.queueID,
            queueItemID: active.queueItemID
        )

        sessions.append(recorded)
        activeSession = nil

        if let qID = active.queueID, let itemID = active.queueItemID {
            applyQueueSessionCompletion(
                queueID: qID,
                itemID: itemID,
                actualSeconds: actualSeconds,
                markItemCompleted: markTaskCompleted
            )
        } else {
            if markTaskCompleted, let idx = tasks.firstIndex(where: { $0.id == active.taskID }) {
                tasks[idx].isCompleted = true
                tasks[idx].completedAt = now
                pendingUndoCompletion = CompletedTaskUndoNotice(
                    taskID: tasks[idx].id,
                    taskTitle: tasks[idx].title,
                    completedAt: now
                )
                if inspectedTaskID == active.taskID {
                    inspectedTaskID = nil
                }
            }

            if markTaskCompleted || selectedTask?.isCompleted == true {
                selectedTaskID = nextTaskEvaluation(at: now)?.task.id
                    ?? tasks.first(where: { !$0.isCompleted })?.id
            }
        }

        if startNextFocus {
            phase = .ready
            startFocus()
            if activeSession == nil { persist() }
        } else if startBreak {
            breakContext = BreakContext(startedAt: now, durationSeconds: breakDurationSeconds)
            phase = .breakTime
            persist()
        } else {
            breakContext = nil
            phase = .ready
            persist()
        }

        return recorded
    }

    /// Logs the overrun session as completed and begins a 5-minute break.
    @discardableResult
    public func logAndStartBreak() -> FocusSession? {
        finishSession(outcome: .completed, markTaskCompleted: false, startBreak: true)
    }

    /// Logs the active session as completed and marks its bound task done.
    @discardableResult
    public func logAndCompleteTask() -> FocusSession? {
        finishSession(outcome: .completed, markTaskCompleted: true, startBreak: false)
    }

    /// Logs the overrun session as completed and immediately starts the next focus block.
    @discardableResult
    public func logAndContinueFocus() -> FocusSession? {
        finishSession(outcome: .completed, markTaskCompleted: false, startNextFocus: true)
    }

    public func skipBreak() {
        guard phase == .breakTime else { return }
        breakContext = nil
        phase = .ready
    }

    // MARK: - Persistence

    /// Reloads durable entities after an external store update, preserving transient timer state.
    public func reloadStoredEntities() throws {
        guard let snapshot = try store.load() else { return }
        tasks = snapshot.tasks
        queues = snapshot.queues
        sessions = snapshot.sessions
        reconcileLocalSelection()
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
        guard activeSession == nil, let queueID = selectedQueueID else { return }
        let queue = queues.first { $0.id == queueID }
        if queue?.openItems.contains(where: { $0.id == selectedQueueItemID }) != true {
            selectedQueueItemID = queue?.headItem?.id
            if selectedQueueItemID == nil { selectedQueueID = nil }
        }
    }

    func persist() {
        let snapshot = FocusStoreSnapshot(
            tasks: tasks,
            queues: queues,
            sessions: sessions,
            selectedTaskID: selectedTaskID,
            selectedQueueID: selectedQueueID,
            selectedQueueItemID: selectedQueueItemID,
            selectedPresetMinutes: selectedDurationMinutes,
            hiddenCalendarIDs: hiddenCalendarIDs
        )
        do {
            try store.save(snapshot)
            lastPersistenceError = nil
        } catch {
            lastPersistenceError = error.localizedDescription
        }
    }
}

/// Task effort projection helpers on `PomodoroEngine`.
extension PomodoroEngine {
    public func completedPomodoroCount(for taskID: UUID) -> Int {
        sessions.reduce(into: 0) { count, session in
            if session.taskID == taskID && session.outcome == .completed {
                count += 1
            }
        }
    }

    public func actualMinutes(for taskID: UUID, includingActiveAt now: Date? = nil) -> Double {
        let recordedSeconds = sessions.reduce(into: 0.0) { total, session in
            if session.taskID == taskID {
                total += session.actualSeconds
            }
        }
        let activeSeconds: TimeInterval
        if let now, let activeSession, activeSession.taskID == taskID {
            activeSeconds = activeSession.elapsedActiveSeconds(at: now)
        } else {
            activeSeconds = 0
        }
        return (recordedSeconds + activeSeconds) / 60.0
    }

    public func effortPips(for task: TaskItem, at now: Date? = nil) -> [EffortPip] {
        let reference = now ?? currentDate
        let completed = completedPomodoroCount(for: task.id)
        let phaseNow = effectivePhase(at: reference)
        let isFocusingTask = activeSession?.taskID == task.id &&
            (phaseNow == .focusing || phaseNow == .paused || phaseNow == .overrun)

        var pips: [EffortPip] = []
        var nextID = 0

        for _ in 0..<completed {
            pips.append(EffortPip(id: nextID, kind: .completed))
            nextID += 1
        }

        if isFocusingTask {
            pips.append(EffortPip(id: nextID, kind: .active))
            nextID += 1
        }

        let activeMinutes = estimate(for: task).activeEstimateMinutes
        let estimated = max(
            1,
            Int((Double(activeMinutes) / Double(TaskItem.standardPomodoroMinutes)).rounded())
        )
        let accounted = completed + (isFocusingTask ? 1 : 0)
        let remaining = max(0, estimated - accounted)
        for _ in 0..<remaining {
            pips.append(EffortPip(id: nextID, kind: .remaining))
            nextID += 1
        }

        if pips.isEmpty {
            pips.append(EffortPip(id: 0, kind: .remaining))
        }

        return pips
    }
}
