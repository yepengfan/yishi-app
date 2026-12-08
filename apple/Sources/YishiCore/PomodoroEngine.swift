import Foundation
import Observation

/// Observable state machine driving focus sessions, flow overrun, breaks, and task effort.
@MainActor
@Observable
public final class PomodoroEngine {
    public internal(set) var tasks: [TaskItem]
    public internal(set) var sessions: [FocusSession]
    public internal(set) var selectedTaskID: UUID?
    public internal(set) var inspectedTaskID: UUID?
    public private(set) var selectedPreset: FocusPreset
    public private(set) var phase: PomodoroPhase
    public internal(set) var activeSession: ActiveSessionContext?
    public private(set) var breakContext: BreakContext?
    public private(set) var lastPersistenceError: String?

    private let clock: any FocusClock
    private let store: any FocusStoreProtocol
    private let breakDurationSeconds: TimeInterval

    public init(
        clock: any FocusClock = SystemFocusClock(),
        store: any FocusStoreProtocol = LocalFocusStore(),
        seedIfEmpty: Bool = true,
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

        let snapshot: FocusStoreSnapshot
        if let loadedSnapshot {
            snapshot = loadedSnapshot
        } else if seedIfEmpty {
            let seeded = FocusSeedData.makeInitialSnapshot(now: clock.now())
            snapshot = seeded
            do {
                try store.save(seeded)
            } catch {
                self.lastPersistenceError = error.localizedDescription
            }
        } else {
            snapshot = FocusStoreSnapshot()
        }

        self.tasks = snapshot.tasks
        self.sessions = snapshot.sessions
        self.inspectedTaskID = nil
        self.selectedPreset = FocusPreset(rawValue: snapshot.selectedPresetMinutes) ?? .classic

        if let storedSelectedID = snapshot.selectedTaskID,
           snapshot.tasks.contains(where: { $0.id == storedSelectedID }) {
            self.selectedTaskID = storedSelectedID
        } else {
            self.selectedTaskID = snapshot.tasks.first(where: { !$0.isCompleted })?.id ?? snapshot.tasks.first?.id
        }
    }

    // MARK: - Derived State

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
        guard let activeSession else { return selectedPreset.seconds }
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
            return TimerFormatter.formatCountdown(remainingSeconds: selectedPreset.seconds)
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

    // MARK: - Task Effort Helpers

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
        let reference = now ?? clock.now()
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

        let estimated: Int
        if let overrideMinutes = task.userOverrideMinutes {
            estimated = max(1, Int((Double(overrideMinutes) / Double(TaskItem.standardPomodoroMinutes)).rounded()))
        } else {
            estimated = task.estimatedPomodoros ?? 0
        }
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

    // MARK: - Controls & State Transitions

    public func selectPreset(_ preset: FocusPreset) {
        guard phase == .ready else { return }
        selectedPreset = preset
        persist()
    }

    public func selectTask(_ taskID: UUID) {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        selectedTaskID = task.id
        if var active = activeSession {
            active.taskID = task.id
            active.taskTitle = task.title
            activeSession = active
        }
        persist()
    }

    public func toggleTaskCompletion(_ taskID: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[index].isCompleted.toggle()
        tasks[index].completedAt = tasks[index].isCompleted ? clock.now() : nil

        if tasks[index].isCompleted {
            if inspectedTaskID == taskID {
                inspectedTaskID = nil
            }
            if selectedTaskID == taskID && activeSession == nil {
                selectedTaskID = nextTaskEvaluation()?.task.id
                    ?? tasks.first(where: { !$0.isCompleted })?.id
                    ?? taskID
            }
        }
        persist()
    }

    public func deleteTask(_ taskID: UUID) {
        guard activeSession?.taskID != taskID else { return }
        tasks.removeAll { $0.id == taskID }
        if inspectedTaskID == taskID {
            inspectedTaskID = nil
        }
        if selectedTaskID == taskID {
            selectedTaskID = nextTaskEvaluation()?.task.id
                ?? tasks.first(where: { !$0.isCompleted })?.id
                ?? tasks.first?.id
        }
        persist()
    }

    public func startFocus() {
        let now = clock.now()
        tick(at: now)
        guard phase == .ready || phase == .breakTime else { return }

        let targetTask: TaskItem
        if let selected = selectedTask {
            targetTask = selected
        } else if let firstOpen = tasks.first(where: { !$0.isCompleted }) {
            selectedTaskID = firstOpen.id
            targetTask = firstOpen
        } else if let firstAny = tasks.first {
            selectedTaskID = firstAny.id
            targetTask = firstAny
        } else {
            let fallback = TaskItem(title: "Focus Session", estimatedPomodoros: 1, createdAt: now)
            tasks.append(fallback)
            selectedTaskID = fallback.id
            targetTask = fallback
        }

        breakContext = nil
        activeSession = ActiveSessionContext(
            taskID: targetTask.id,
            taskTitle: targetTask.title,
            startedAt: now,
            plannedSeconds: selectedPreset.seconds,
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
            outcome: outcome
        )

        sessions.append(recorded)
        activeSession = nil

        if markTaskCompleted, let idx = tasks.firstIndex(where: { $0.id == active.taskID }) {
            tasks[idx].isCompleted = true
            tasks[idx].completedAt = now
            if let nextOpen = tasks.first(where: { !$0.isCompleted }) {
                selectedTaskID = nextOpen.id
            }
        }

        if startNextFocus {
            phase = .ready
            startFocus()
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

    func persist() {
        let snapshot = FocusStoreSnapshot(
            tasks: tasks,
            sessions: sessions,
            selectedTaskID: selectedTaskID,
            selectedPresetMinutes: selectedPreset.minutes
        )
        do {
            try store.save(snapshot)
            lastPersistenceError = nil
        } catch {
            lastPersistenceError = error.localizedDescription
        }
    }
}
