import SwiftUI
import YishiCore

struct PlanningTaskRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let now: Date
    let isNext: Bool
    let showsCalendarDate: Bool
    var reorder = PlanningRowReorder.none
    var isReminderHighlighted = false
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void
    let onDelete: () -> Void

    private var isRunning: Bool { engine.presentedTimerTarget == .task(evaluation.id) }

    @ViewBuilder
    var body: some View {
        switch reorder {
        case .none:
            card.contextMenu { menu }
        #if os(macOS)
        case .dragAndDrop:
            card
                .draggable(TodayTaskDrag(taskID: evaluation.id))
                .contextMenu { menu }
        #else
        case .inPlace:
            // The list's native reorder owns touch and hold, so no context menu competes with the lift.
            card
        #endif
        }
    }

    private var card: some View {
        Group {
            if isRunning {
                RunningRowClock { _ in
                    let liveNow = engine.currentDate
                    row(at: liveNow, accent: CompactTimerStyle.accent(for: engine, at: liveNow))
                }
            } else {
                row(at: now, accent: nil)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-row-\(evaluation.id)")
        .planningCardPreviewShape(cornerRadius: isNext ? 18 : 15)
    }

    @ViewBuilder
    private var menu: some View {
        if !isRunning {
            Button(action: onLaunchFocus) {
                Label(String(localized: "Start Focus", bundle: .module), systemImage: "play.fill")
            }
        }
        Button(action: onTap) {
            Label(String(localized: "Edit Task", bundle: .module), systemImage: "pencil")
        }
        Button(action: onComplete) {
            Label(String(localized: "Mark Complete", bundle: .module), systemImage: "checkmark.circle")
        }
        if engine.activeSession?.taskID != evaluation.id {
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func row(at date: Date, accent: Color?) -> some View {
        let isSelected = engine.inspectedTaskID == evaluation.id || isReminderHighlighted
        let pips = engine.effortPips(for: evaluation.task, at: date)
        if isNext {
            PlanningNextHeroRow(
                engine: engine, evaluation: evaluation, pips: pips, runningAccent: accent,
                isSelected: isSelected, now: date,
                onTap: onTap, onComplete: onComplete, onLaunchFocus: onLaunchFocus
            )
        } else {
            PlanningStandardTaskRow(
                engine: engine, evaluation: evaluation, pips: pips, runningAccent: accent,
                isSelected: isSelected, now: date,
                showsCalendarDate: showsCalendarDate,
                onTap: onTap, onComplete: onComplete, onLaunchFocus: onLaunchFocus
            )
        }
    }
}

/// Refreshes the running task row once a second.
private struct RunningRowClock<Content: View>: View {
    @ViewBuilder let content: (Int) -> Content

    #if os(macOS)
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in content(0) }
    }
    #else
    @State private var tick = 0

    /// A repeating `TimelineView` in a `List` row redraws the row without pause, which keeps the app busy and makes
    /// the list cancel a reorder on release. A plain state change refreshes the row once and lets the list settle.
    var body: some View {
        content(tick)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    tick &+= 1
                }
            }
    }
    #endif
}

/// How a task row takes part in manual Today ordering.
enum PlanningRowReorder {
    case none
    #if os(macOS)
    /// The row is a mouse drag source for the per-row Today drop targets.
    case dragAndDrop
    #else
    /// The enclosing `List` lifts the row in place and opens a slot between rows.
    case inPlace
    #endif
}

struct TaskCompletionCircle: View {
    let completed: Bool

    var body: some View {
        Image(systemName: completed ? "checkmark.circle.fill" : "circle")
            .font(.body)
            .foregroundStyle(completed ? YishiPalette.focus : .secondary)
            .frame(minWidth: 24, minHeight: 24)
    }
}

/// Hero card representing the `Next #1` task in the anti-slip ranked list.
struct PlanningNextHeroRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let pips: [EffortPip]
    let runningAccent: Color?
    let isSelected: Bool
    let now: Date
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let effort = TaskEffortDots(pips: pips, activeInk: runningAccent ?? YishiPalette.focus)
        PlanningTaskRowLayout {
            Button(action: onComplete) {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Mark \(evaluation.task.title) complete", bundle: .module))
            .accessibilityIdentifier("task-complete-\(evaluation.id)")

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                    if runningAccent != nil {
                        InProgressMark(engine: engine, now: now)
                    } else {
                        Text(PlanningFormatting.nextKicker(for: evaluation))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(YishiPalette.focus)
                    }

                    Text(evaluation.task.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    TaskDueSubtitle(
                        task: evaluation.task, now: now, urgent: evaluation.isUrgent,
                        estimatedMinutes: evaluation.estimate.activeEstimateMinutes
                    )
                    .font(.caption2)
                    TaskNextStepLine(task: evaluation.task)
                    effort.accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-details-\(evaluation.id)")
            .accessibilityValue(TaskStepText.rowProgress(
                for: evaluation.task, effort: effort.effortAccessibilityValue(includingInProgress: runningAccent == nil)
            ))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } timer: {
            TimerRowButton(
                engine: engine, target: .task(evaluation.id), title: evaluation.task.title,
                identifier: "task-timer-\(evaluation.id)", isNextTask: true, onOpen: onLaunchFocus
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSelected ? YishiPalette.focus : YishiPalette.focusTrack, lineWidth: 1.5)
        )
        .shadow(
            color: isSelected ? YishiPalette.focusTrack : Color.clear,
            radius: isSelected ? 4 : 0
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Restrained standard row for ranked tasks below `Next #1`.
struct PlanningStandardTaskRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let pips: [EffortPip]
    let runningAccent: Color?
    let isSelected: Bool
    let now: Date
    let showsCalendarDate: Bool
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let borderColor: Color = isSelected
            ? YishiPalette.quadrantAccent(for: evaluation.quadrant)
            : YishiPalette.hairline
        let effort = TaskEffortDots(pips: pips, activeInk: runningAccent ?? YishiPalette.focus)

        PlanningTaskRowLayout {
            Button(action: onComplete) {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Mark \(evaluation.task.title) complete", bundle: .module))
            .accessibilityIdentifier("task-complete-\(evaluation.id)")

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 3) {
                    VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                        if runningAccent != nil {
                            InProgressMark(engine: engine, now: now)
                        }
                        Text(evaluation.task.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(evaluation.quadrant.rawValue)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(quadrantColor(evaluation.quadrant))
                        TaskDueSubtitle(
                            task: evaluation.task, now: now, urgent: evaluation.isUrgent,
                            estimatedMinutes: evaluation.estimate.activeEstimateMinutes, showsCalendarDate: showsCalendarDate,
                            showsOverdue: evaluation.slackStatus == .overdue
                        )
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption2.monospacedDigit())
                    TaskNextStepLine(task: evaluation.task)
                    effort.accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-details-\(evaluation.id)")
            .accessibilityValue(TaskStepText.rowProgress(
                for: evaluation.task, effort: effort.effortAccessibilityValue(includingInProgress: runningAccent == nil)
            ))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } timer: {
            TimerRowButton(
                engine: engine, target: .task(evaluation.id), title: evaluation.task.title,
                identifier: "task-timer-\(evaluation.id)", onOpen: onLaunchFocus
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(borderColor, lineWidth: isSelected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func quadrantColor(_ quadrant: EisenhowerQuadrant) -> Color {
        YishiPalette.quadrantAccent(for: quadrant)
    }
}

private struct PlanningTaskRowLayout<Details: View, Timer: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let details: () -> Details
    @ViewBuilder let timer: () -> Timer

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(spacing: 10, content: details)
            timer()
        }
    }
}

/// Restrained completed row inside the bottom collapsed disclosure with 1-tap restore.
struct PlanningCompletedTaskRow: View {
    let task: TaskItem
    let actualMinutes: Double
    let now: Date
    let onRestore: () -> Void
    let onInspect: () -> Void

    var body: some View {
        let completedText = PlanningFormatting.completedAtLabel(for: task.completedAt, relativeTo: now)
        let actualText = PlanningFormatting.actualDurationLabel(minutes: actualMinutes)

        HStack(spacing: 10) {
            Button(action: onRestore) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(YishiPalette.quadrantQ2Accent)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Restore task \(task.title)", bundle: .module))
            .accessibilityIdentifier("task-restore-\(task.id)")

            Button(action: onInspect) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.subheadline)
                        .strikethrough(true, color: .secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text("\(completedText) · \(actualText)", bundle: .module)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .opacity(0.84)
    }
}

/// Lightweight 3.5-second frosted undo toast shown after completing a task.
struct PlanningUndoCompletion: View {
    let engine: PomodoroEngine
    let referenceNow: Date

    var body: some View {
        if let notice = engine.activeUndoCompletion(at: referenceNow) {
            PlanningUndoToastPill(notice: notice, now: referenceNow) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.undoTaskCompletion()
                }
            }
            #if os(iOS)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            #else
            .padding(.horizontal, 4)
            .padding(.bottom, 10)
            #endif
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct PlanningUndoToastPill: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    let notice: CompletedTaskUndoNotice
    let now: Date
    let onUndo: () -> Void

    var body: some View {
        TaskUndoToastPill(
            message: message,
            undoLabel: String(localized: "Undo completion of \(notice.taskTitle)", bundle: .module),
            undoID: "task-completion-undo",
            onUndo: onUndo
        )
    }

    private var message: String {
        guard let deadline = notice.nextDueDate else {
            return String(localized: "Completed “\(notice.taskTitle)”", bundle: .module)
        }
        let date = notice.nextDueAllDay ? TaskItem.localDate(forEncodedAllDay: deadline, calendar: calendar) : deadline
        let day = PlanningFormatting.taskDayLabel(date, relativeTo: now, calendar: calendar, locale: locale)
        let next = notice.nextDueAllDay ? day : "\(day) \(PlanningFormatting.taskTimeLabel(date, calendar: calendar, locale: locale))"
        return String(localized: "Completed · Next \(next)", bundle: .module)
    }
}

struct TaskUndoToastPill: View {
    let message: String
    let undoLabel: String
    let undoID: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(message)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(String(localized: "Undo", bundle: .module), action: onUndo)
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(YishiPalette.focus)
                .accessibilityLabel(undoLabel)
                .accessibilityIdentifier(undoID)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 4)
    }

}

/// Default-collapsed bottom disclosure showing completed tasks with 1-tap restore.
struct PlanningCompletedDisclosureSection: View {
    let completedTasks: [TaskItem]
    let isExpanded: Bool
    let now: Date
    let actualMinutes: (UUID) -> Double
    let canDelete: (UUID) -> Bool
    let onToggleExpanded: () -> Void
    let onRestore: (UUID) -> Void
    let onInspect: (TaskItem) -> Void
    let onDelete: (UUID) -> Void

    var body: some View {
        let isExpanded = Binding(get: { isExpanded }, set: { expanded in
            if expanded != isExpanded { onToggleExpanded() }
        })
        let label = PlanningDisclosureLabel(title: Text("Completed · \(completedTasks.count)", bundle: .module))
        #if os(iOS)
        PlanningDisclosureRows(isExpanded: isExpanded, label: label) { rows }
        #else
        DisclosureGroup(isExpanded: isExpanded) {
            VStack(spacing: 8) { rows }
                .padding(.top, 4)
        } label: {
            label
        }
        .tint(.secondary)
        #endif
    }

    @ViewBuilder
    private var rows: some View {
        ForEach(completedTasks) { task in
            PlanningCompletedTaskRow(
                task: task,
                actualMinutes: actualMinutes(task.id),
                now: now,
                onRestore: { onRestore(task.id) },
                onInspect: { onInspect(task) }
            )
            .planningCardPreviewShape(cornerRadius: 14)
            .id(PlanningScrollTarget.completedTask(task.id))
            .contextMenu {
                Button {
                    onRestore(task.id)
                } label: {
                    Label(String(localized: "Restore to active", bundle: .module), systemImage: "arrow.uturn.backward.circle")
                }

                if canDelete(task.id) {
                    Divider()
                    Button(role: .destructive) {
                        onDelete(task.id)
                    } label: {
                        Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                    }
                }
            }
            .planningListRow()
        }

        Color.clear
            .frame(height: 1)
            .id(PlanningScrollTarget.completed)
            .planningListRow(spacing: 0)
    }
}
