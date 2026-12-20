import SwiftUI
import YishiCore

/// Main Pomodoro focus screen combining the zero-modal scrollable Liquid Glass ribbon,
/// rotating dial with meeting arcs, task check circle, effort pips,
/// and Liquid Glass action controls.
public struct FocusScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)
    @Bindable private var engine: PomodoroEngine
    @State private var calendarController: CalendarTimelineController
    private let overrideNow: Date?
    private let onCollapse: (() -> Void)?
    private let onReturnToPlanning: (() -> Void)?
    private let onReturnToQueue: (() -> Void)?
    private let initialDemoInspectOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool

    @State private var showingEffortPopover: Bool = false
    @State private var showingCalendarSheet: Bool = false
    @State private var appliedDemoSheet: Bool = false
    @State private var inspectStart: Date?
    @State private var confirmingStepCompletion = false
    @State private var stepCompletion: StepCompletionRequest?
    #if os(iOS)
    @State private var focusTickAnchor = Self.tickAnchor
    #endif

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        onCollapse: (() -> Void)? = nil,
        onReturnToPlanning: (() -> Void)? = nil,
        onReturnToQueue: (() -> Void)? = nil,
        initialDemoInspectOffsetMinutes: Double? = nil,
        initialDemoOpenCalendarSheet: Bool = false
    ) {
        self.engine = engine
        self._calendarController = State(initialValue: calendarController ?? CalendarTimelineController())
        self.overrideNow = overrideNow
        self.onCollapse = onCollapse
        self.onReturnToPlanning = onReturnToPlanning
        self.onReturnToQueue = onReturnToQueue
        self.initialDemoInspectOffsetMinutes = initialDemoInspectOffsetMinutes
        self.initialDemoOpenCalendarSheet = initialDemoOpenCalendarSheet
    }

    private var tickInterval: TimeInterval {
        switch engine.phase {
        case .focusing, .overrun, .breakTime:
            return 1
        case .ready, .paused, .breakOver:
            return 30
        }
    }

    private var timelineAnchor: Date {
        #if os(iOS)
        focusTickAnchor
        #else
        Self.tickAnchor
        #endif
    }

    public var body: some View {
        TimelineView(.periodic(from: timelineAnchor, by: tickInterval)) { context in
            let now = overrideNow ?? engine.currentDate
            focusContent(at: now)
                .onChange(of: context.date) { _, newDate in
                    guard overrideNow == nil else { return }
                    engine.tick()
                    Task {
                        await calendarController.refreshIfNeeded(for: newDate)
                    }
                }
        }
        #if os(iOS)
        .onChange(of: engine.activeSession?.countdownEnd, initial: true) { _, _ in
            if let anchor = engine.activeFocusAnchor(relativeTo: .now) {
                focusTickAnchor = anchor
            }
        }
        #endif
        .task {
            let reference = overrideNow ?? engine.currentDate
            await calendarController.refresh(for: reference)
            if initialDemoOpenCalendarSheet && !appliedDemoSheet {
                appliedDemoSheet = true
                showingCalendarSheet = true
            }
            await calendarController.observeSystemStoreChanges()
        }
        .sheet(isPresented: $showingCalendarSheet) {
            CalendarFilterSheet(
                engine: engine,
                controller: calendarController
            )
        }
        .modifier(TaskStepUndoOverlay(engine: engine))
        .confirmTaskStepCompletion(
            stepCompletion?.title ?? "", completeLabel: stepCompletion?.completeLabel ?? "",
            isPresented: $confirmingStepCompletion
        ) {
            guard let request = stepCompletion, engine.completeWithDoneSteps(request.target) else { return }
            if case .queueItem = request.target {
                (onReturnToQueue ?? onReturnToPlanning)?()
            } else {
                onReturnToPlanning?()
            }
        }
    }

    @ViewBuilder
    private func focusContent(at now: Date) -> some View {
        let phase = engine.effectivePhase(at: now)
        let accentRole = engine.timerAccent(at: now)
        let accent = YishiPalette.timerAccent(for: accentRole)
        let segments = engine.ribbonSegments(at: now)
        let busyEvents = engine.visibleBusyEvents(from: calendarController.events)
        let plannedDuration = engine.activeSession?.plannedSeconds ?? engine.selectedDurationSeconds
        let initialInspectStart = now.addingTimeInterval((initialDemoInspectOffsetMinutes ?? 0) * 60)
        let inspection = DayTimelineEngine.ribbonInspection(
            inspectStart: inspectStart ?? initialInspectStart,
            durationSeconds: plannedDuration,
            now: now,
            busyEvents: busyEvents
        )
        let focusTarget = engine.currentFocusTarget

        VStack(spacing: 0) {
            CalendarFocusRibbonView(
                now: now,
                sessions: engine.sessions,
                segments: segments,
                ribbonEvents: engine.visibleRibbonEvents(from: calendarController.events),
                inspectStart: Binding(
                    get: { inspectStart ?? initialInspectStart },
                    set: { inspectStart = $0 }
                ),
                inspection: inspection,
                calendarAuthorized: calendarController.authorizationState == .fullAccess,
                nowMarkerColor: accent,
                onCollapse: onCollapse,
                onOpenCalendarSheet: {
                    showingCalendarSheet = true
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)

            GeometryReader { space in
                let maxDiameter: CGFloat = {
                    #if os(iOS)
                    310
                    #else
                    FocusDialArtwork.size
                    #endif
                }()
                let layout = TimerPageLayout(space: space.size, target: focusTarget, maxDiameter: maxDiameter)
                VStack(spacing: 0) {
                    Spacer(minLength: layout.topSpace)
                    VStack(spacing: 12) {
                        FocusDialView(
                            engine: engine,
                            now: now,
                            accent: accent,
                            inspection: inspection,
                            busyEvents: busyEvents
                        )
                        .scaleEffect(layout.diameter / FocusDialArtwork.size)
                        .frame(width: layout.diameter, height: layout.diameter)

                        focusTargetSection(target: focusTarget, at: now)
                            .padding(.horizontal, 24)

                        AnimatedTimerAccent(slateAmount: accentRole == .slate ? 1 : 0) { tint in
                            actionControls(phase: phase, focusTarget: focusTarget, accent: tint)
                        }
                        .animation(YishiPalette.timerAccentAnimation, value: accentRole)
                    }
                    Spacer(minLength: max(0, layout.undoSpace - layout.bottomSpace))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, layout.bottomSpace)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func focusTargetSection(target: FocusTarget?, at now: Date) -> some View {
        switch target {
        case .task(let task):
            VStack(spacing: 10) {
                taskTitleRow(selectedTask: task)
                if let step = task.nextStep, !task.isCompleted {
                    TaskTimerStepButton(task: task, step: step) {
                        checkCurrentStep(step, of: .task(task.id), title: task.title)
                    }
                }
                effortPipsButton(for: task, at: now)
            }
        case .queueItem(let queue, let item):
            let evaluation = engine.queueEvaluation(for: queue.id, at: now)
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(YishiPalette.queueAccent(for: queue.accent))
                        .frame(width: 6, height: 6)
                    Text(queue.name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                    if let evaluation {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(QueueFormatting.cycleStatText(for: evaluation))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(
                                evaluation.isBudgetMet ? YishiPalette.quadrantQ2Accent : .secondary
                            )
                    }
                }
                HStack(spacing: 10) {
                    Button {
                        _ = engine.completeFocusedTask()
                        (onReturnToQueue ?? onReturnToPlanning)?()
                    } label: {
                        Image(systemName: "circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Complete queue item \(item.title)", bundle: .module))

                    Text(item.title)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2)

                if let step = item.nextStep, !item.isCompleted {
                    TaskTimerStepButton(task: item, step: step) {
                        checkCurrentStep(step, of: .queueItem(queueID: queue.id, itemID: item.id), title: item.title)
                    }
                }

                Text(QueueFormatting.itemSpentLabel(for: item))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        case nil:
            taskTitleRow(selectedTask: nil)
        }
    }

    /// Checks the timer's current step; time keeps recording on the task or queue item.
    private func checkCurrentStep(_ step: TaskStep, of target: TimerTarget, title: String) {
        guard engine.checkStep(step.id, in: target, offersUndo: true) else { return }
        let label = if case .queueItem = target {
            String(localized: "Complete Item", bundle: .module)
        } else {
            String(localized: "Complete Task", bundle: .module)
        }
        stepCompletion = StepCompletionRequest(target: target, title: title, completeLabel: label)
        confirmingStepCompletion = true
    }

    @ViewBuilder
    private func taskTitleRow(selectedTask: TaskItem?) -> some View {
        if let selectedTask {
            HStack(spacing: 10) {
                if selectedTask.isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .accessibilityLabel(String(localized: "Completed \(selectedTask.title)", bundle: .module))
                } else {
                    Button {
                        _ = engine.completeFocusedTask()
                        onReturnToPlanning?()
                    } label: {
                        Image(systemName: "circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Complete task \(selectedTask.title)", bundle: .module))
                    .accessibilityIdentifier("focus-complete")
                }

                Text(selectedTask.title)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .accessibilityElement(children: .contain)
        } else {
            Button {
                onReturnToPlanning?()
            } label: {
                Text("Add a task in Plan", bundle: .module)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .tint(nil as Color?)
            .accessibilityLabel(String(localized: "Add a task in Plan", bundle: .module))
        }
    }

    private func effortPipsButton(for task: TaskItem, at now: Date) -> some View {
        let pips = engine.effortPips(for: task, at: now)
        let completedCount = pips.filter { $0.kind == .completed }.count

        return Button {
            showingEffortPopover = true
        } label: {
            TaskEffortDots(
                pips: pips, activeInk: CompactTimerStyle.accent(for: engine, at: now), diameter: 9, limit: 10
            )
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .tint(nil as Color?)
        .popover(isPresented: $showingEffortPopover, arrowEdge: .bottom) {
            EffortSummaryPopover(
                task: task,
                completedCount: completedCount,
                actualMinutes: engine.actualMinutes(for: task.id, includingActiveAt: now)
            )
        }
        .accessibilityLabel(String(localized: "Task effort", bundle: .module))
        .accessibilityValue(TaskEffortDots.includingInProgress(
            Text("\(completedCount) completed", bundle: .module),
            isInProgress: pips.contains { $0.kind == .active }
        ))
    }
}

extension FocusScreenView {
    private func actionControls(phase: PomodoroPhase, focusTarget: FocusTarget?, accent: Color) -> some View {
        let canStartFocus = focusTarget != nil
        let isQueueTarget = focusTarget?.isQueueItem == true

        return GlassEffectContainer(spacing: 20) {
            HStack(spacing: 20) {
                switch phase {
                case .ready:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: String(localized: "Start Focus", bundle: .module),
                        tint: accent,
                        action: { engine.startFocus() }
                    )
                    .disabled(!canStartFocus)
                    .opacity(canStartFocus ? 1.0 : 0.4)

                case .focusing, .paused:
                    let paused = phase == .paused
                    prominentCircleButton(
                        systemImage: paused ? "play.fill" : "pause.fill",
                        label: paused
                            ? String(localized: "Resume Focus", bundle: .module)
                            : String(localized: "Pause Focus", bundle: .module),
                        tint: accent,
                        action: paused ? engine.resumeFocus : engine.pauseFocus
                    )
                    stopFocusButton(isQueueTarget: isQueueTarget)

                case .overrun:
                    secondaryCircleButton(
                        systemImage: "cup.and.saucer",
                        label: String(
                            localized: "Log and Start a \(FocusText.minutes(engine.settings.breakMinutes)) Break",
                            bundle: .module
                        ),
                        action: { engine.logAndStartBreak() }
                    )
                    completeFocusButton(isQueueTarget: isQueueTarget)
                    secondaryCircleButton(
                        systemImage: "play.fill",
                        label: String(localized: "Log & Continue Focus", bundle: .module),
                        action: { engine.logAndContinueFocus() }
                    )
                    .tint(accent)

                case .breakTime:
                    secondaryCircleButton(
                        systemImage: "forward.end",
                        label: String(localized: "Skip Break", bundle: .module),
                        action: { engine.skipBreak() }
                    )
                    nextBlockButton(enabled: canStartFocus, accent: accent)

                case .breakOver:
                    nextBlockButton(enabled: canStartFocus, accent: accent)
                }
            }
        }
    }

    private func nextBlockButton(enabled: Bool, accent: Color) -> some View {
        prominentCircleButton(
            systemImage: "play.fill",
            label: String(localized: "Start Next Focus", bundle: .module),
            tint: accent,
            action: engine.startFocus
        )
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.4)
    }

    private func completeFocusButton(isQueueTarget: Bool) -> some View {
        prominentCircleButton(
            systemImage: "checkmark",
            label: isQueueTarget
                ? String(localized: "Log and Complete Queue Item", bundle: .module)
                : String(localized: "Log & Complete Task", bundle: .module),
            action: {
                _ = engine.logAndCompleteTask()
                if isQueueTarget {
                    (onReturnToQueue ?? onReturnToPlanning)?()
                } else {
                    onReturnToPlanning?()
                }
            }
        )
    }

    private func stopFocusButton(isQueueTarget: Bool) -> some View {
        secondaryCircleButton(
            systemImage: "stop.fill",
            label: String(localized: "End Focus Session", bundle: .module),
            action: {
                _ = engine.stopFocusSession()
                if isQueueTarget {
                    (onReturnToQueue ?? onReturnToPlanning)?()
                } else {
                    onReturnToPlanning?()
                }
            }
        )
    }

    private func prominentCircleButton(
        systemImage: String,
        label: String,
        tint: Color = YishiPalette.focus,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .frame(width: 28, height: 28)
                .padding(10)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .tint(tint)
        .accessibilityLabel(label)
        .accessibilityIdentifier("focus-control-\(systemImage)")
    }

    private func secondaryCircleButton(
        systemImage: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.medium))
                .frame(width: 28, height: 28)
                .padding(10)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .accessibilityIdentifier("focus-control-\(systemImage)")
    }

}

private struct EffortSummaryPopover: View {
    let task: TaskItem
    let completedCount: Int
    let actualMinutes: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
                .font(.headline)
                .lineLimit(2)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Actual", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(FocusText.compactMinutes(Int(actualMinutes.rounded())))
                        .font(.title3.weight(.medium).monospacedDigit())
                }

                if let estimatedMinutes = task.estimatedMinutes {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Estimate", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("About \(FocusText.compactMinutes(estimatedMinutes))", bundle: .module)
                            .font(.title3.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sessions", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(completedCount, format: .number)
                        .font(.title3.weight(.medium).monospacedDigit())
                }
            }
        }
        .padding(14)
        .frame(minWidth: 220, alignment: .leading)
    }
}
