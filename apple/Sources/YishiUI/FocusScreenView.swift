import SwiftUI
import YishiCore

/// Main Pomodoro focus screen combining the morphing calendar ribbon, Apple Clock ring,
/// task check circle, effort pips, and Liquid Glass controls.
public struct FocusScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)
    private static let reservedTopRibbonSlotHeight: CGFloat = 68

    @Bindable private var engine: PomodoroEngine
    @State private var calendarController: CalendarTimelineController
    private let overrideNow: Date?
    private let onReturnToPlanning: (() -> Void)?
    private let initialDemoExpandedOffsetMinutes: Double?
    private let initialDemoOpenCalendarSheet: Bool

    @State private var showingEffortPopover: Bool = false
    @State private var showingCalendarSheet: Bool = false
    @State private var isRibbonExpanded: Bool = false
    @State private var appliedDemoSheet: Bool = false

    public init(
        engine: PomodoroEngine,
        calendarController: CalendarTimelineController? = nil,
        overrideNow: Date? = nil,
        onReturnToPlanning: (() -> Void)? = nil,
        initialDemoExpandedOffsetMinutes: Double? = nil,
        initialDemoOpenCalendarSheet: Bool = false
    ) {
        self.engine = engine
        self._calendarController = State(initialValue: calendarController ?? CalendarTimelineController())
        self.overrideNow = overrideNow
        self.onReturnToPlanning = onReturnToPlanning
        self.initialDemoExpandedOffsetMinutes = initialDemoExpandedOffsetMinutes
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
        let plannedDuration = engine.activeSession?.plannedSeconds ?? engine.selectedPreset.seconds
        let selectedTask: TaskItem? = if let activeID = engine.activeSession?.taskID {
            engine.tasks.first(where: { $0.id == activeID })
        } else {
            engine.selectedTask.flatMap { $0.isCompleted ? nil : $0 }
        }

        ZStack(alignment: .top) {
            // Fixed-anchor base column so ribbon expansion / readout appearance NEVER shifts the ring vertically.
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
                    onSelectPreset: { preset in
                        engine.selectPreset(preset)
                    }
                )

                Spacer(minLength: 22)

                VStack(spacing: 10) {
                    taskTitleRow(selectedTask: selectedTask)

                    if let selectedTask {
                        effortPipsButton(for: selectedTask, at: now)
                    }
                }
                .padding(.horizontal, 24)

                Spacer(minLength: 26)

                actionControls(phase: phase, canStartFocus: selectedTask != nil)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isRibbonExpanded ? 0.38 : 1.0)
            .allowsHitTesting(!isRibbonExpanded)
            .animation(.easeInOut(duration: 0.24), value: isRibbonExpanded)

            // One-tap dimmed dismiss backdrop while expanded.
            if isRibbonExpanded {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            isRibbonExpanded = false
                        }
                    }
                    .accessibilityLabel("收起时间轴")
                    .accessibilityAddTraits(.isButton)
            }

            // Top overlay: Morphing Unified Liquid Glass Timeline Ribbon + Band 3 Readout Capsule.
            CalendarFocusRibbonView(
                now: now,
                sessions: engine.sessions,
                segments: segments,
                busyEvents: busyEvents,
                plannedDurationSeconds: plannedDuration,
                calendarAuthorized: calendarController.authorizationState == .fullAccess,
                isExpanded: $isRibbonExpanded,
                onOpenCalendarSheet: {
                    showingCalendarSheet = true
                },
                initialDemoInspectOffsetMinutes: initialDemoExpandedOffsetMinutes
            )
            .padding(.horizontal, isRibbonExpanded ? 14 : 20)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ViewBuilder
    private func actionControls(phase: PomodoroPhase, canStartFocus: Bool) -> some View {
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
                    stopFocusButton

                case .paused:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "继续专注",
                        action: { engine.resumeFocus() }
                    )
                    stopFocusButton

                case .overrun:
                    secondaryCircleButton(
                        systemImage: "cup.and.saucer",
                        label: "记录并开始 5 分钟休息",
                        action: { engine.logAndStartBreak() }
                    )
                    prominentCircleButton(
                        systemImage: "checkmark",
                        label: "记录并完成任务",
                        action: {
                            _ = engine.logAndCompleteTask()
                            onReturnToPlanning?()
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

    private var stopFocusButton: some View {
        secondaryCircleButton(
            systemImage: "stop.fill",
            label: "结束本段番茄",
            action: {
                _ = engine.stopFocusSession()
                onReturnToPlanning?()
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
