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

    public internal(set) var tasks: [TaskItem] {
        didSet { storedPlanningHistory = nil }
    }
    public internal(set) var queues: [BudgetedQueue]
    public internal(set) var sessions: [FocusSession] {
        didSet { storedPlanningHistory = nil }
    }
    public internal(set) var selectedTaskID: UUID?
    public internal(set) var selectedQueueID: UUID?
    public internal(set) var selectedQueueItemID: UUID?
    public internal(set) var inspectedTaskID: UUID?
    public internal(set) var pendingUndoCompletion: CompletedTaskUndoNotice?
    var pendingRestore: RestoredTaskUndoNotice?
    var pendingMove: TaskMoveUndoNotice?
    package internal(set) var pendingStepUndo: TaskStepUndoNotice?
    public internal(set) var pendingQueueItemUndo: CompletedQueueItemUndoNotice?
    var heldDeletion: HeldDeletion?
    public internal(set) var pendingSessionChange: SessionChangeUndoNotice?
    /// A task that a widget completes, while the app still has to ask how much time to record.
    package internal(set) var requestedCompletion: TimerTarget?
    /// What the person chose to record, while the action that ends the timer runs.
    @ObservationIgnored var chosenRecord: FocusSession?
    @ObservationIgnored var widgetCompletions = WidgetCompletions()
    public internal(set) var hiddenCalendarIDs: Set<String>
    /// The calendar and time zone the device has now.
    @ObservationIgnored var deviceCalendar: () -> Calendar = { .current }
    @ObservationIgnored var storedPlanningHistory: PlanningHistory?
    var storedDurationMinutes: Int
    public var selectedDurationMinutes: Int { timerDraft?.durationMinutes ?? storedDurationMinutes }
    public internal(set) var timerDraft: TimerDraft?
    public internal(set) var selectedPreset: FocusPreset
    public internal(set) var phase: PomodoroPhase
    public internal(set) var activeSession: ActiveSessionContext?
    public internal(set) var breakContext: BreakContext?
    public internal(set) var timerAlertsAcknowledgedThrough: Date?
    public internal(set) var mindfulBreakRecorder: MindfulBreakRecorder?
    public internal(set) var storageStatus: FocusStorageStatus

    private let clock: any FocusClock
    let store: any FocusStoreProtocol
    public var settings: FocusSettings {
        didSet {
            if settings != oldValue { settingsChanged?(settings) }
        }
    }
    @ObservationIgnored private var settingsChanged: ((FocusSettings) -> Void)?
    @ObservationIgnored var storageChanged: ((FocusStorageStatus) -> Void)?
    /// When a closed file was first tried with the app open and the device unlocked.
    @ObservationIgnored var closedFileRetriesBegan: Date?
    @ObservationIgnored var taskWidgetChanged: ((TaskWidgetSnapshot) -> Void)?

    public func observeSettingsChanges(_ onChange: @escaping (FocusSettings) -> Void) {
        settingsChanged = onChange
    }

    public func observeTaskWidgetChanges(_ onChange: @escaping (TaskWidgetSnapshot) -> Void) {
        taskWidgetChanged = onChange
        publishTaskWidgetSnapshot()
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
        self.tasks = []
        self.queues = []
        self.sessions = []
        self.hiddenCalendarIDs = []
        self.storedDurationMinutes = FocusPreset.classic.minutes
        self.selectedPreset = .classic
        self.storageStatus = store.status
        restoreFromStore()
    }

    // MARK: - Derived State

    public var selectedDurationSeconds: TimeInterval {
        TimeInterval(selectedDurationMinutes * 60)
    }

    public var currentDate: Date {
        clock.now()
    }

    public func delay(until date: Date) -> TimeInterval { clock.delay(until: date) }

    package func systemDate(for date: Date) -> Date { clock.systemDate(for: date) }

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
        timerAlertsAcknowledgedThrough = now
        syncMindfulBreakTracking()
        persist()
    }

    public func pauseFocus() {
        let now = clock.now()
        tick(at: now)
        guard phase == .focusing || phase == .overrun, var active = activeSession else { return }
        active.accumulatedActiveSeconds = active.elapsedActiveSeconds(at: now)
        active.lastResumedAt = nil
        active.lastPausedAt = now
        activeSession = active
        phase = .paused
        syncMindfulBreakTracking()
        persist()
    }

    public func resumeFocus() {
        let now = clock.now()
        guard phase == .paused, var active = activeSession else { return }
        if let pausedAt = active.lastPausedAt {
            active.pauses = (active.pauses ?? []) + [FocusPause(startedAt: pausedAt, endedAt: now)]
        }
        active.lastResumedAt = now
        active.lastPausedAt = nil
        activeSession = active
        phase = active.accumulatedActiveSeconds >= active.plannedSeconds ? .overrun : .focusing
        syncMindfulBreakTracking()
        persist()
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
        if activeSession != nil { timerAlertsAcknowledgedThrough = now }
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

        let previousRecord = sessions.first { $0.id == active.sessionID }
        let chosen = chosenRecord.flatMap { $0.id == active.sessionID ? $0 : nil }
        let recorded = previousRecord ?? chosen ?? active.recorded(endingAt: now, outcome: outcome)

        if previousRecord == nil { sessions.append(recorded) }
        activeSession = nil

        if let qID = active.queueID, let itemID = active.queueItemID {
            applyQueueSessionCompletion(
                queueID: qID,
                itemID: itemID,
                actualSeconds: previousRecord == nil ? recorded.actualSeconds : 0,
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

    /// Logs the overrun session as completed and immediately starts the next focus block.
    @discardableResult
    public func logAndContinueFocus() -> FocusSession? {
        finishSession(outcome: .completed, markTaskCompleted: false, startNextFocus: true)
    }
}

extension PomodoroEngine {
    var supportsWallClockCountdown: Bool { clock is SystemFocusClock }
}
