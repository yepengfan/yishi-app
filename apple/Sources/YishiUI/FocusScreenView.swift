import SwiftUI
import YishiCore

/// Main Pomodoro focus screen combining the 6h ribbon, Apple Clock ring, task pips, and Liquid Glass controls.
public struct FocusScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Bindable private var engine: PomodoroEngine
    private let overrideNow: Date?

    @State private var showingNewTaskSheet: Bool = false
    @State private var showingEffortPopover: Bool = false
    @State private var showingCheckInPopover: Bool = false

    public init(engine: PomodoroEngine, overrideNow: Date? = nil) {
        self.engine = engine
        self.overrideNow = overrideNow
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { context in
            let now = overrideNow ?? context.date
            focusContent(at: now)
                .onChange(of: context.date) { _, newDate in
                    guard overrideNow == nil else { return }
                    engine.tick(at: newDate)
                }
        }
        .sheet(isPresented: $showingNewTaskSheet) {
            NewTaskSheet(engine: engine) { createdID in
                engine.selectTask(createdID)
            }
        }
    }

    @ViewBuilder
    private func focusContent(at now: Date) -> some View {
        let phase = engine.effectivePhase(at: now)
        let segments = engine.ribbonSegments(at: now)
        let selectedTask = engine.selectedTask

        VStack(spacing: 0) {
            FocusRibbon6hView(segments: segments, now: now)
                .padding(.horizontal, 20)
                .padding(.top, 12)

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
                taskPickerMenu(selectedTask: selectedTask)

                if let selectedTask {
                    effortPipsButton(for: selectedTask, at: now)
                }
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 26)

            actionControls(phase: phase)
                .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func taskPickerMenu(selectedTask: TaskItem?) -> some View {
        Menu {
            let openTasks = engine.incompleteTasks
            if !openTasks.isEmpty {
                ForEach(openTasks) { task in
                    Button {
                        engine.selectTask(task.id)
                    } label: {
                        if task.id == selectedTask?.id {
                            Label(task.title, systemImage: "checkmark")
                        } else {
                            Text(task.title)
                        }
                    }
                }
            }

            Divider()

            Button {
                showingNewTaskSheet = true
            } label: {
                Label("New Task", systemImage: "plus")
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedTask?.title ?? "Select Task")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active task")
        .accessibilityValue(selectedTask?.title ?? "None")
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
    private func actionControls(phase: PomodoroPhase) -> some View {
        GlassEffectContainer(spacing: 20) {
            HStack(spacing: 20) {
                switch phase {
                case .ready:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "Start focus",
                        action: { engine.startFocus() }
                    )

                case .focusing:
                    secondaryCircleButton(
                        systemImage: "pause.fill",
                        label: "Pause focus",
                        action: { engine.pauseFocus() }
                    )
                    prominentCircleButton(
                        systemImage: "checkmark",
                        label: "Finish session",
                        action: { showingCheckInPopover = true }
                    )
                    .popover(isPresented: $showingCheckInPopover, arrowEdge: .top) {
                        sessionCheckInPopover
                    }

                case .paused:
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "Resume focus",
                        action: { engine.resumeFocus() }
                    )
                    secondaryCircleButton(
                        systemImage: "checkmark",
                        label: "Finish session",
                        action: { showingCheckInPopover = true }
                    )
                    .popover(isPresented: $showingCheckInPopover, arrowEdge: .top) {
                        sessionCheckInPopover
                    }

                case .overrun:
                    secondaryCircleButton(
                        systemImage: "cup.and.saucer",
                        label: "Log session and start 5 minute break",
                        action: { engine.logAndStartBreak() }
                    )
                    prominentCircleButton(
                        systemImage: "checkmark",
                        label: "Log session and complete task",
                        action: { engine.logAndCompleteTask() }
                    )
                    secondaryCircleButton(
                        systemImage: "play.fill",
                        label: "Log session and continue focus",
                        action: { engine.logAndContinueFocus() }
                    )

                case .breakTime:
                    secondaryCircleButton(
                        systemImage: "forward.end",
                        label: "Skip break",
                        action: { engine.skipBreak() }
                    )
                    prominentCircleButton(
                        systemImage: "play.fill",
                        label: "Start next focus",
                        action: { engine.startFocus() }
                    )
                }
            }
        }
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

    private var sessionCheckInPopover: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                showingCheckInPopover = false
                engine.finishSession(outcome: .completed)
            } label: {
                Label("Complete Session", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)

            Button {
                showingCheckInPopover = false
                engine.logAndCompleteTask()
            } label: {
                Label("Complete & Finish Task", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)

            Divider()

            Button {
                showingCheckInPopover = false
                engine.finishSession(outcome: .interrupted)
            } label: {
                Label("Log as Interrupted", systemImage: "circle.dashed")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)
        }
        .padding(14)
        .frame(minWidth: 210)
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
