#if os(macOS)
import SwiftUI
import YishiCore

struct YishiMenuBarTimerCard: View {
    let engine: PomodoroEngine
    let phase: PomodoroPhase
    let target: FocusTarget?
    let readout: MenuBarTimerReadout

    @State private var stepCompletionTask: TaskItem?
    @State private var confirmingStepCompletion = false

    var body: some View {
        let now = readout.updatedAt ?? engine.currentDate
        let isOverrun = phase == .overrun || (phase == .paused && engine.overrunSeconds(at: now) > 0)
        let accent = CompactTimerStyle.accent(for: engine, at: now)
        VStack(alignment: .leading, spacing: 7) {
            Text(verbatim: caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
                .accessibilityAddTraits(.isHeader)

            if let title = target?.title ?? engine.breakContext?.taskTitle ?? engine.activeSession?.taskTitle {
                titleRow(title)
            }

            HStack(spacing: 8) {
                MiniTimerDial(
                    fraction: isOverrun ? engine.overrunProgress(at: now) : engine.ringProgress(at: now),
                    color: accent, pointerColor: accent
                )
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)

                CompactTimerStyle.readout(for: engine, at: now, fallback: readout.text(for: engine))
                    .font(.system(size: 28, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .accessibilityIdentifier("menu-timer-readout")
                Spacer()
                controls(accent: accent)
            }

            if let current = MenuBarCardState.timer(phase, target).currentStep {
                TaskTimerStepButton(task: current.task, step: current.step) {
                    if engine.checkTaskStep(current.step.id, in: current.task.id, offersUndo: true) {
                        stepCompletionTask = current.task
                        confirmingStepCompletion = true
                    }
                }
            }

            if case .task(let task) = target {
                TaskEffortDots(pips: engine.effortPips(for: task, at: now), diameter: 9, spacing: 5)
                    .accessibleSummary
            }
        }
        .modifier(TaskStepUndoOverlay(engine: engine, showsInline: true))
        .confirmTaskStepCompletion(stepCompletionTask?.title ?? "", isPresented: $confirmingStepCompletion) {
            if let id = stepCompletionTask?.id { engine.completeTaskWithDoneSteps(id) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .focusSection()
    }

    private var caption: String {
        switch phase {
        case .ready, .focusing, .overrun: String(localized: "Focusing", bundle: .module)
        case .paused: String(localized: "Paused", bundle: .module)
        case .breakTime: String(localized: "Break", bundle: .module)
        case .breakOver: String(localized: "Break over", bundle: .module)
        }
    }

    private func titleRow(_ title: String) -> some View {
        HStack(spacing: 7) {
            if !phase.isMenuBarBreak, let target {
                Button {
                    engine.completeFocusedTask()
                } label: {
                    TaskCompletionCircle(completed: false)
                }
                .buttonStyle(.plain)
                .focusable(interactions: .edit)
                .accessibilityLabel(completionLabel(for: target))
                .accessibilityIdentifier("menu-current-complete")
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(phase.isMenuBarBreak ? .secondary : .primary)
                .lineLimit(2)
                .accessibilityIdentifier("menu-current-title")
        }
    }

    private func completionLabel(for target: FocusTarget) -> Text {
        switch target {
        case .task(let task):
            Text("Complete task \(task.title)", bundle: .module)
        case .queueItem(_, let item):
            Text("Complete queue item \(item.title)", bundle: .module)
        }
    }

    @ViewBuilder
    private func controls(accent: Color) -> some View {
        if phase.isMenuBarBreak {
            if phase == .breakTime {
                control("forward.end", label: Text("Skip Break", bundle: .module), action: engine.skipBreak)
                    .buttonStyle(.glass)
                    .foregroundStyle(accent)
            }
            control("play.fill", label: Text("Start Next Focus", bundle: .module), action: engine.startFocus)
                .buttonStyle(.glassProminent)
                .tint(accent)
                .disabled(target == nil)
        } else {
            let paused = phase == .paused
            CompactTimerToggle(engine: engine, paused: paused, accent: accent, accessibilityLabel: toggleLabel(paused: paused))
                .help(toggleLabel(paused: paused))
                .focusable(interactions: .edit)
                .accessibilityIdentifier("menu-timer-toggle")

            control("stop.fill", label: Text("End Focus Session", bundle: .module)) {
                engine.stopFocusSession()
            }
            .buttonStyle(.glass)
            .foregroundStyle(accent)
            .accessibilityIdentifier("menu-timer-stop")
        }
    }

    private func toggleLabel(paused: Bool) -> Text {
        paused ? Text("Resume Focus", bundle: .module) : Text("Pause Focus", bundle: .module)
    }

    private func control(_ symbol: String, label: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 24, height: 24)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .help(label)
        .focusable(interactions: .edit)
    }
}
#endif
