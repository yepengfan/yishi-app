import SwiftUI
import YishiCore

struct PlanningTaskRow: View {
    @ScaledMetric(relativeTo: .caption2) private var dotDiameter = 11.0

    let engine: PomodoroEngine
    let evaluation: PlannedTaskEvaluation
    let now: Date
    let isNext: Bool
    let place: PlanningRowPlace
    /// Off where the day stands above the row.
    let showsDay: Bool
    let moveDay: TaskMoveDay
    var reorder = PlanningRowReorder.none
    var isHighlighted = false
    let onTap: () -> Void
    let onComplete: () -> Void
    let onLaunchFocus: () -> Void
    let onMove: () -> Void
    let onDelete: () -> Void

    private var isRunning: Bool { engine.presentedTimerTarget == .task(evaluation.id) }
    /// The task of the running or paused timer keeps its day and cannot be deleted.
    private var canMoveOrDelete: Bool { engine.activeSession?.taskID != evaluation.id }

    var body: some View {
        #if os(iOS)
        content.swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canMoveOrDelete {
                deleteButton.tint(YishiPalette.destructive)
                Button(action: onMove) {
                    Label(moveDay.title, systemImage: moveDay.symbol)
                }
                .tint(YishiPalette.overrun)
            }
        }
        #else
        content
        #endif
    }

    @ViewBuilder
    private var content: some View {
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
        .planningCardPreviewShape()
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
        if canMoveOrDelete {
            Divider()
            Button(action: onMove) {
                Label(moveDay.actionTitle, systemImage: moveDay.symbol)
            }
            deleteButton
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive, action: onDelete) {
            Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
        }
    }

    private func row(at date: Date, accent: Color?) -> some View {
        let isSelected = engine.inspectedTaskID == evaluation.id || isHighlighted
        return PlanningTaskRowLayout {
            Button(action: onComplete) {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Mark \(evaluation.task.title) complete", bundle: .module))
            .accessibilityIdentifier("task-complete-\(evaluation.id)")

            details(at: date, accent: accent)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
        } timer: {
            TimerRowButton(
                engine: engine, target: .task(evaluation.id), title: evaluation.task.title,
                identifier: "task-timer-\(evaluation.id)", isNextTask: isNext, onOpen: onLaunchFocus
            )
        }
        .padding(.horizontal, PlanningRowPlace.horizontalPadding)
        .padding(.vertical, isNext ? 13 : 11)
        // The separator starts below the title, past the circle.
        .planningCard(place, separatorInset: 34, isSelected: isSelected, isNext: isNext)
    }

    private func details(at date: Date, accent: Color?) -> some View {
        let pips = engine.effortPips(for: evaluation.task, at: date)
        let diameter = min(dotDiameter, 20)
        let dots = pips.hasStarted
            ? TaskEffortDots(
                pips: pips, activeInk: accent ?? YishiPalette.focus, diameter: diameter, spacing: diameter * 0.45
            )
            : nil
        return Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                    if accent != nil {
                        InProgressMark(engine: engine, now: date)
                    }
                    Text(evaluation.task.title)
                        .font(.subheadline.weight(isNext ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TaskDueSubtitle(
                    task: evaluation.task, now: date, urgent: evaluation.isUrgent,
                    estimatedMinutes: evaluation.estimate.activeEstimateMinutes, dots: dots,
                    showsDay: showsDay, showsOverdue: evaluation.slackStatus == .overdue
                )
                .font(.caption2)
                TaskNextStepLine(task: evaluation.task)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("task-details-\(evaluation.id)")
        .accessibilityValue(TaskStepText.rowProgress(
            for: evaluation.task, priority: PlanningFormatting.priorityLabel(for: evaluation.quadrant),
            effort: dots?.effortAccessibilityValue(includingInProgress: accent == nil)
        ))
    }
}

extension TaskMoveDay {
    var title: String {
        switch self {
        case .today: String(localized: "Today", bundle: .module)
        case .tomorrow: String(localized: "Tomorrow", bundle: .module)
        }
    }

    var actionTitle: String {
        switch self {
        case .today: String(localized: "Move to Today", bundle: .module)
        case .tomorrow: String(localized: "Move to Tomorrow", bundle: .module)
        }
    }

    var symbol: String {
        switch self {
        case .today: "calendar"
        case .tomorrow: "calendar.badge.clock"
        }
    }
}

/// Where a row sits in the card it shares with its neighbors.
struct PlanningRowPlace: Equatable {
    static let cornerRadius: CGFloat = 18
    static let horizontalPadding: CGFloat = 13

    var isFirst = true
    var isLast = true

    init() {}

    init(index: Int, count: Int) {
        isFirst = index == 0
        isLast = index == count - 1
    }
}

extension View {
    /// Draws the part of a shared card behind one row. Each row is a list row of its own, so the list can still
    /// reorder it and scroll to it.
    func planningCard(
        _ place: PlanningRowPlace = PlanningRowPlace(), separatorInset: CGFloat = 0, isSelected: Bool = false,
        isNext: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: PlanningRowPlace.cornerRadius, style: .continuous)
        let border = isNext ? (isSelected ? YishiPalette.focus : YishiPalette.focusTrack) : YishiPalette.hairline
        // The card runs past the edges that touch a neighbor, where the row cuts it off.
        let overlap = PlanningRowPlace.cornerRadius
        return background {
            shape.fill(YishiPalette.cardSurface)
                .overlay { if isSelected && !isNext { shape.fill(YishiPalette.focusTrack) } }
                .overlay { shape.strokeBorder(border, lineWidth: isNext ? 1.5 : 1) }
                .padding(.top, place.isFirst ? 0 : -overlap)
                .padding(.bottom, place.isLast ? 0 : -overlap)
                .clipped()
        }
        .overlay(alignment: .top) {
            if !place.isFirst {
                Divider()
                    .padding(.leading, PlanningRowPlace.horizontalPadding + separatorInset)
                    .padding(.trailing, PlanningRowPlace.horizontalPadding)
            }
        }
        .contentShape(shape)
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
    /// `nil` keeps the size of the symbol.
    var minSide: CGFloat? = 24

    var body: some View {
        Image(systemName: completed ? "checkmark.circle.fill" : "circle")
            .font(.body)
            .foregroundStyle(completed ? YishiPalette.focus : .secondary)
            .frame(minWidth: minSide, minHeight: minSide)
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
