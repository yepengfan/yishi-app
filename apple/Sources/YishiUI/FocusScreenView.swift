import SwiftUI
import YishiCore

/// Main Pomodoro focus screen combining the zero-modal scrollable Liquid Glass ribbon,
/// Braun Apple Clock dial with next-60m meeting boundary arc, task check circle, effort pips,
/// and Liquid Glass action controls.
public struct FocusScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)
    private static let reservedTopRibbonSlotHeight: CGFloat = 58

    @Bindable private var engine: PomodoroEngine
    @State private var calendarController: CalendarTimelineController
    private let overrideNow: Date?
    private let onReturnToPlanning: (() -> Void)?
    private let onReturnToQueue: (() -> Void)?
    private let initialDemoInspectOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool

    @State private var showingEffortPopover: Bool = false
    @State private var showingCalendarSheet: Bool = false
    @State private var appliedDemoSheet: Bool = false
    @State private var inspectStart: Date?

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        onReturnToPlanning: (() -> Void)? = nil,
        onReturnToQueue: (() -> Void)? = nil,
        initialDemoInspectOffsetMinutes: Double? = nil,
        initialDemoOpenCalendarSheet: Bool = false
    ) {
        self.engine = engine
        self._calendarController = State(initialValue: calendarController ?? CalendarTimelineController())
        self.overrideNow = overrideNow
        self.onReturnToPlanning = onReturnToPlanning
        self.onReturnToQueue = onReturnToQueue
        self.initialDemoInspectOffsetMinutes = initialDemoInspectOffsetMinutes
        self.initialDemoOpenCalendarSheet = initialDemoOpenCalendarSheet
    }

    private var tickInterval: TimeInterval {
        switch engine.phase {
        case .focusing, .overrun, .breakTime:
            return 1
        case .ready, .paused:
            return 30
        }
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: tickInterval)) { context in
            let now = overrideNow ?? context.date
            focusContent(at: now)
                .onChange(of: context.date) { _, newDate in
                    guard overrideNow == nil else { return }
                    engine.tick(at: newDate)
                    Task {
                        await calendarController.refreshIfNeeded(for: newDate)
                    }
                }
        }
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
    }

    @ViewBuilder
    private func focusContent(at now: Date) -> some View {
        let phase = engine.effectivePhase(at: now)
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
        let dialProjectedDuration = engine.activeSession != nil
            ? engine.remainingFocusSeconds(at: now)
            : engine.selectedDurationSeconds
        let dialMeetingSnapshot = DayTimelineEngine.dialMeetingSnapshot(
            now: now,
            selectedDurationSeconds: dialProjectedDuration,
            busyEvents: busyEvents
        )
        let focusTarget = engine.currentFocusTarget

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: Self.reservedTopRibbonSlotHeight)

                Spacer(minLength: 20)

                AppleClockRingView(
                    timeText: engine.displayTimeText(at: now),
                    progress: engine.ringProgress(at: now),
                    overrunProgress: engine.overrunProgress(at: now),
                    phase: phase,
                    selectedPreset: engine.selectedPreset,
                    selectedDurationMinutes: engine.selectedDurationMinutes,
                    dialMeetingSnapshot: dialMeetingSnapshot,
                    inspectionInfoLine: inspection.infoLine,
                    onSelectPreset: { preset in
                        engine.selectPreset(preset)
                    },
                    onSelectDurationMinutes: { minutes in
                        engine.selectDuration(minutes: minutes)
                    }
                )

                Spacer(minLength: 20)

                focusTargetSection(target: focusTarget, at: now)
                    .padding(.horizontal, 24)

                Spacer(minLength: 24)

                actionControls(phase: phase, focusTarget: focusTarget)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            CalendarFocusRibbonView(
                now: now,
                sessions: engine.sessions,
                segments: segments,
                busyEvents: busyEvents,
                inspectStart: Binding(
                    get: { inspectStart ?? initialInspectStart },
                    set: { inspectStart = $0 }
                ),
                inspection: inspection,
                calendarAuthorized: calendarController.authorizationState == .fullAccess,
                onOpenCalendarSheet: {
                    showingCalendarSheet = true
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func focusTargetSection(target: FocusTarget?, at now: Date) -> some View {
        switch target {
        case .task(let task):
            VStack(spacing: 10) {
                taskTitleRow(selectedTask: task)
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
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(YishiPalette.subtleFill, in: Capsule())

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
                    .accessibilityLabel("完成队列项 \(item.title)")

                    Text(item.title)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2)

                Text(QueueFormatting.itemSpentLabel(for: item))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        case nil:
            taskTitleRow(selectedTask: nil)
        }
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
                        .accessibilityLabel("已完成 \(selectedTask.title)")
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
                    .accessibilityLabel("完成任务 \(selectedTask.title)")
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
                Text("去规划页添加任务")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(YishiPalette.subtleFill, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("去规划页添加任务")
        }
    }

    private func effortPipsButton(for task: TaskItem, at now: Date) -> some View {
        let pips = engine.effortPips(for: task, at: now)
        let displayedPips = Array(pips.prefix(10))
        let overflowCount = max(0, pips.count - displayedPips.count)

        return Button {
            showingEffortPopover = true
        } label: {
            HStack(spacing: 6) {
                ForEach(displayedPips) { pip in
                    Image(systemName: pipSymbol(for: pip.kind))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(pipColor(for: pip.kind))
                }
                if overflowCount > 0 {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingEffortPopover, arrowEdge: .bottom) {
            EffortSummaryPopover(
                task: task,
                completedCount: engine.completedPomodoroCount(for: task.id),
                actualMinutes: engine.actualMinutes(for: task.id, includingActiveAt: now)
            )
        }
        .accessibilityLabel("Task effort")
        .accessibilityValue("\(engine.completedPomodoroCount(for: task.id)) completed")
    }
}

extension FocusScreenView {
    @ViewBuilder
    private func actionControls(phase: PomodoroPhase, focusTarget: FocusTarget?) -> some View {
        let canStartFocus = focusTarget != nil
        let isQueueTarget = focusTarget?.isQueueItem == true

        GlassEffectContainer(spacing: 20) {
            HStack(spacing: 20) {
                switch phase {
                case .ready:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "开始专注",
                        action: { engine.startFocus() }
                    )
                    .disabled(!canStartFocus)
                    .opacity(canStartFocus ? 1.0 : 0.4)

                case .focusing:
                    prominentCircleButton(
                        systemImage: "pause.fill",
                        label: "暂停专注",
                        action: { engine.pauseFocus() }
                    )
                    stopFocusButton(isQueueTarget: isQueueTarget)

                case .paused:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "继续专注",
                        action: { engine.resumeFocus() }
                    )
                    stopFocusButton(isQueueTarget: isQueueTarget)

                case .overrun:
                    secondaryCircleButton(
                        systemImage: "cup.and.saucer",
                        label: "记录并开始 5 分钟休息",
                        action: { engine.logAndStartBreak() }
                    )
                    prominentCircleButton(
                        systemImage: "checkmark",
                        label: isQueueTarget ? "记录并完成队列项" : "记录并完成任务",
                        action: {
                            _ = engine.logAndCompleteTask()
                            if isQueueTarget {
                                (onReturnToQueue ?? onReturnToPlanning)?()
                            } else {
                                onReturnToPlanning?()
                            }
                        }
                    )
                    secondaryCircleButton(
                        systemImage: "play.fill",
                        label: "记录并继续下一段专注",
                        action: { engine.logAndContinueFocus() }
                    )

                case .breakTime:
                    secondaryCircleButton(
                        systemImage: "forward.end",
                        label: "跳过休息",
                        action: { engine.skipBreak() }
                    )
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "开始下一段专注",
                        action: { engine.startFocus() }
                    )
                    .disabled(!canStartFocus)
                    .opacity(canStartFocus ? 1.0 : 0.4)
                }
            }
        }
    }

    private func stopFocusButton(isQueueTarget: Bool) -> some View {
        secondaryCircleButton(
            systemImage: "stop.fill",
            label: "结束本段番茄",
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
        .tint(YishiPalette.focus)
        .accessibilityLabel(label)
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
    }

    private func pipSymbol(for kind: EffortPip.Kind) -> String {
        switch kind {
        case .completed, .active:
            return "circle.fill"
        case .remaining:
            return "circle.dashed"
        }
    }

    private func pipColor(for kind: EffortPip.Kind) -> Color {
        switch kind {
        case .completed:
            return .primary
        case .active:
            return YishiPalette.focus
        case .remaining:
            return .secondary.opacity(0.65)
        }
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
                    Text("Actual")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(Int(actualMinutes.rounded()))m")
                        .font(.title3.weight(.medium).monospacedDigit())
                }

                if let estimatedMinutes = task.estimatedMinutes {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Estimate")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("~\(estimatedMinutes)m")
                            .font(.title3.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sessions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(completedCount)")
                        .font(.title3.weight(.medium).monospacedDigit())
                }
            }
        }
        .padding(14)
        .frame(minWidth: 220, alignment: .leading)
    }
}
