import SwiftUI
import YishiCore

struct PlanningTaskRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let now: Date
    let isNext: Bool
    let showsCalendarDate: Bool
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let isSelected = engine.inspectedTaskID == evaluation.id
        if isNext {
            PlanningNextHeroRow(
                engine: engine, evaluation: evaluation, pips: engine.effortPips(for: evaluation.task, at: now),
                isSelected: isSelected, now: now, onTap: onTap, onComplete: onComplete, onLaunchFocus: onLaunchFocus
            )
        } else {
            PlanningStandardTaskRow(
                engine: engine, evaluation: evaluation, isSelected: isSelected, now: now, showsCalendarDate: showsCalendarDate,
                onTap: onTap, onComplete: onComplete, onLaunchFocus: onLaunchFocus
            )
        }
    }
}

struct TaskCompletionCircle: View {
    let completed: Bool

    var body: some View {
        Image(systemName: completed ? "checkmark.circle.fill" : "circle")
            .font(.body)
            .foregroundStyle(completed ? YishiPalette.focus : .secondary)
            .frame(width: 24, height: 24)
    }
}

/// Hero card representing the `Next #1` task in the anti-slip ranked list.
struct PlanningNextHeroRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let pips: [EffortPip]
    let isSelected: Bool
    let now: Date
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {

        PlanningTaskRowLayout {
            Button(action: onComplete) {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Mark \(evaluation.task.title) complete", bundle: .module))
            .accessibilityIdentifier("task-complete-\(evaluation.id)")

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(PlanningFormatting.nextKicker(for: evaluation))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(YishiPalette.focus)

                    Text(evaluation.task.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    TaskDueSubtitle(
                        task: evaluation.task, now: now, urgent: evaluation.isUrgent,
                        estimatedMinutes: evaluation.estimate.activeEstimateMinutes
                    )
                    .font(.caption2)
                    EffortPipsStrip(pips: pips)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-details-\(evaluation.id)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } timer: {
            TimerRowButton(
                engine: engine, target: .task(evaluation.id), title: evaluation.task.title,
                isNextTask: true, onOpen: onLaunchFocus
            )
            .accessibilityIdentifier("task-timer-\(evaluation.id)")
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-row-\(evaluation.id)")
    }
}

/// Restrained standard row for ranked tasks below `Next #1`.
struct PlanningStandardTaskRow: View {
    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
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

        PlanningTaskRowLayout {
            Button(action: onComplete) {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Mark \(evaluation.task.title) complete", bundle: .module))
            .accessibilityIdentifier("task-complete-\(evaluation.id)")

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(evaluation.task.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(evaluation.quadrant.rawValue)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(quadrantColor(evaluation.quadrant))
                        TaskDueSubtitle(
                            task: evaluation.task, now: now, urgent: evaluation.isUrgent,
                            estimatedMinutes: evaluation.estimate.activeEstimateMinutes, showsCalendarDate: showsCalendarDate
                        )
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.caption2.monospacedDigit())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-details-\(evaluation.id)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } timer: {
            TimerRowButton(
                engine: engine, target: .task(evaluation.id), title: evaluation.task.title,
                onOpen: onLaunchFocus
            )
            .accessibilityIdentifier("task-timer-\(evaluation.id)")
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

private struct EffortPipsStrip: View {
    let pips: [EffortPip]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(pips.prefix(8)) { pip in
                Image(systemName: pip.kind == .remaining ? "circle.dashed" : "circle.fill")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(pipColor(for: pip.kind))
            }
            if pips.count > 8 {
                Image(systemName: "ellipsis")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pipColor(for kind: EffortPip.Kind) -> Color {
        switch kind {
        case .completed: .primary
        case .active: YishiPalette.focus
        case .remaining: .secondary.opacity(0.6)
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
struct PlanningUndoToastPill: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    let notice: CompletedTaskUndoNotice
    let now: Date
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
                .accessibilityLabel(String(localized: "Undo completion of \(notice.taskTitle)", bundle: .module))
                .accessibilityIdentifier("task-completion-undo")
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
        #if os(macOS)
        DisclosureGroup(isExpanded: Binding(get: { isExpanded }, set: { expanded in
            if expanded != isExpanded { onToggleExpanded() }
        })) {
            VStack(spacing: 8) { rows }
                .padding(.top, 4)
        } label: {
            PlanningDisclosureLabel(title: Text("Completed · \(completedTasks.count)", bundle: .module))
        }
        .tint(.secondary)
        #else
        Button(action: onToggleExpanded) {
            HStack(spacing: 6) {
                Text("Completed · \(completedTasks.count)", bundle: .module)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.horizontal, 6)
            .padding(.top, 10)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "\(completedTasks.count) completed tasks", bundle: .module))
        .accessibilityIdentifier("task-completed-disclosure")
        .accessibilityValue(isExpanded
            ? String(localized: "Expanded", bundle: .module)
            : String(localized: "Collapsed", bundle: .module))

        if isExpanded { rows }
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
        }

        Color.clear
            .frame(height: 1)
            .id(PlanningScrollTarget.completed)
    }
}
