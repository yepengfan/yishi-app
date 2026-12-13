import Foundation
import Observation

/// Transient notice emitted when a task is completed so the Planning UI can present a 3.5s Undo pill.
public struct CompletedTaskUndoNotice: Equatable, Identifiable, Sendable {
    public static let defaultDisplayDuration: TimeInterval = 3.5

    public let id: UUID
    public let taskID: UUID
    public let taskTitle: String
    public let completedAt: Date
    public let nextDueDate: Date?
    public let nextDueAllDay: Bool
    let recurrence: TaskRecurrenceSchedule?
    let nextTaskID: UUID?

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        taskTitle: String,
        completedAt: Date,
        recurrence: TaskRecurrenceSchedule? = nil,
        successor: TaskItem? = nil
    ) {
        self.id = id
        self.taskID = taskID
        self.taskTitle = taskTitle
        self.completedAt = completedAt
        self.recurrence = recurrence
        self.nextTaskID = successor?.id
        self.nextDueDate = successor?.deadline
        self.nextDueAllDay = successor?.isDueAllDay ?? false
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
    private var storedDurationMinutes: Int
    public var selectedDurationMinutes: Int { timerDraft?.durationMinutes ?? storedDurationMinutes }
    public internal(set) var timerDraft: TimerDraft?
    public private(set) var selectedPreset: FocusPreset
    public internal(set) var phase: PomodoroPhase
    public internal(set) var activeSession: ActiveSessionContext?
    public internal(set) var breakContext: BreakContext?
    public internal(set) var mindfulBreakRecorder: MindfulBreakRecorder?
    public private(set) var lastPersistenceError: String?

    private let clock: any FocusClock
    private let store: any FocusStoreProtocol
    public var settings: FocusSettings {
        didSet {
            if settings != oldValue { settingsChanged?(settings) }
        }
    }
    @ObservationIgnored private var settingsChanged: ((FocusSettings) -> Void)?

    public func observeSettingsChanges(_ onChange: @escaping (FocusSettings) -> Void) {
        settingsChanged = onChange
    }
    internal var runningSettings: FocusSettings

    public init(
        clock: any FocusClock = SystemFocusClock(),
        store: any FocusStoreProtocol = LocalFocusStore(),
        settings: FocusSettings = FocusSettings()
    ) {
        self.clock = clock
        self.store = store
        self.settings = settings
        self.runningSettings = settings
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
        self.storedDurationMinutes = clampedMinutes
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
        if reconcileLegacyRecurringCompletions() { persist() }
    }

    // MARK: - Derived State

    public var selectedDurationSeconds: TimeInterval {
        TimeInterval(selectedDurationMinutes * 60)
    }

    public var currentDate: Date {
        clock.now()
    }

    public func delay(until date: Date) -> TimeInterval { clock.delay(until: date) }

    func systemDate(for date: Date) -> Date { clock.systemDate(for: date) }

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
        case .ready, .breakTime, .breakOver:
            return false
        }
    }

    // MARK: - Persistence

    public func selectPreset(_ preset: FocusPreset) {
        guard phase == .ready else { return }
        if timerDraft != nil {
            timerDraft?.durationMinutes = preset.minutes
            return
        }
        selectedPreset = preset
        storedDurationMinutes = preset.minutes
        persist()
    }

    public func selectDuration(minutes: Int) {
        guard phase == .ready else { return }
        let clamped = Self.clampedFocusDurationMinutes(minutes)
        guard clamped != selectedDurationMinutes else { return }
        if timerDraft != nil {
            timerDraft?.durationMinutes = clamped
            return
        }
        storedDurationMinutes = clamped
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
        if let rest = breakContext {
            prepareNextBlock(after: rest)
        }
        guard phase == .ready else { return }
        runningSettings = settings
        if let draft = timerDraft {
            discardUnstartedTimer()
            guard resolveTimerTarget(draft.target) != nil else { return }
            storedDurationMinutes = draft.durationMinutes
            selectedPreset = FocusPreset(rawValue: draft.durationMinutes) ?? .classic
            switch draft.target {
            case .task(let id):
                selectedTaskID = id
                selectedQueueID = nil
                selectedQueueItemID = nil
            case .queueItem(let queueID, let itemID):
                selectedQueueID = queueID
                selectedQueueItemID = itemID
            }
        }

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
        syncMindfulBreakTracking()
        persist()
    }

    private func prepareNextBlock(after rest: BreakContext) {
        discardBreak()
        if let target = rest.target, resolveTimerTarget(target) != nil {
            timerDraft = TimerDraft(target: target, durationMinutes: settings.focusMinutes)
        }
    }

    public func pauseFocus() {
        let now = clock.now()
        tick(at: now)
        guard phase == .focusing || phase == .overrun, var active = activeSession else { return }
        active.accumulatedActiveSeconds = active.elapsedActiveSeconds(at: now)
        active.lastResumedAt = nil
        activeSession = active
        phase = .paused
        syncMindfulBreakTracking()
    }

    public func resumeFocus() {
        let now = clock.now()
        guard phase == .paused, var active = activeSession else { return }
        active.lastResumedAt = now
        activeSession = active
        phase = active.accumulatedActiveSeconds >= active.plannedSeconds ? .overrun : .focusing
        syncMindfulBreakTracking()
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
        if let rest = scheduledBreak, rest.startedAt <= now {
            if markTaskCompleted {
                return finishSession(at: rest.startedAt, outcome: .completed, markTaskCompleted: true)
            }
            tick(at: now)
            return sessions.last
        }
        return finishSession(
            at: now, outcome: outcome, markTaskCompleted: markTaskCompleted,
            startBreak: startBreak, startNextFocus: startNextFocus
        )
    }

    @discardableResult
    func finishSession(
        at now: Date,
        outcome: SessionOutcome,
        markTaskCompleted: Bool = false,
        startBreak: Bool = false,
        startNextFocus: Bool = false,
        scheduledBreak: BreakContext? = nil
    ) -> FocusSession? {
        guard let active = activeSession else { return nil }
        let target = activeTimerTarget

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
                recordTaskCompletion(at: idx, completedAt: now)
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
            if let target, runningSettings.focusMinutes != settings.focusMinutes {
                timerDraft = TimerDraft(target: target, durationMinutes: settings.focusMinutes)
            }
            phase = .ready
            startFocus()
            if activeSession == nil {
                syncMindfulBreakTracking()
                persist()
            }
        } else if startBreak {
            breakContext = scheduledBreak ?? BreakContext(
                startedAt: now, durationSeconds: TimeInterval(settings.breakMinutes * 60),
                target: target, sessionID: active.sessionID, taskTitle: active.taskTitle
            )
            phase = .breakTime
            syncMindfulBreakTracking()
            persist()
        } else {
            breakContext = nil
            phase = .ready
            syncMindfulBreakTracking()
            persist()
        }

        return recorded
    }

    /// Logs the overrun session as completed and begins a break.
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
        let now = currentDate
        tick(at: now)
        guard phase == .breakTime else { return }
        finishBreak(at: now)
    }

    func finishBreak(at date: Date) {
        if let rest = breakContext { mindfulBreakRecorder?.finish(rest, at: date) }
        phase = .breakOver
    }

    func discardBreak() {
        if phase == .breakTime { finishBreak(at: currentDate) }
        breakContext = nil
        phase = .ready
    }

    func discardUnavailableBreak() {
        guard let target = breakContext?.target, resolveTimerTarget(target) == nil else { return }
        discardBreak()
    }

    // MARK: - Persistence

    /// Reloads durable entities after an external store update, preserving transient timer state.
    public func reloadStoredEntities() throws {
        guard let snapshot = try store.load() else { return }
        tasks = snapshot.tasks
        queues = snapshot.queues
        sessions = snapshot.sessions
        discardUnavailableBreak()
        let repaired = reconcileLegacyRecurringCompletions()
        reconcileLocalSelection()
        if repaired { persist() }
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
            selectedPresetMinutes: storedDurationMinutes,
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
