import SwiftUI
import UniformTypeIdentifiers
import YishiCore

struct PlanningVisibleTaskGroups {
    let main: [PlannedTaskEvaluation]
    let today: [PlannedTaskEvaluation]
    let undated: [PlannedTaskEvaluation]
    let later: [PlannedTaskEvaluation]
    let hasManualTodayOrder: Bool

    var nextID: UUID? { today.first?.id ?? undated.first?.id }

    init(_ groups: PlanningTaskGroups, evaluations: [PlannedTaskEvaluation]) {
        let byID = Dictionary(uniqueKeysWithValues: evaluations.map { ($0.id, $0) })
        main = groups.main.compactMap { byID[$0.id] }
        today = groups.today.compactMap { byID[$0.id] }
        undated = groups.undated.compactMap { byID[$0.id] }
        later = groups.later.compactMap { byID[$0.id] }
        hasManualTodayOrder = groups.hasManualTodayOrder
    }
}

struct PlanningPriorityHeader: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    let groups: PlanningVisibleTaskGroups
    let engine: PomodoroEngine
    let onBackToNext: () -> Void

    private var title: LocalizedStringKey {
        if groups.today.isEmpty { return "Priority order · \(groups.main.count)" }
        return "Today · \(groups.today.count)"
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title, bundle: .module)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("task-priority-title")

            Spacer(minLength: 0)
            if engine.inspectedTaskID != nil && engine.inspectedTaskID != groups.nextID {
                Button(action: onBackToNext) {
                    Text("Back to Next", bundle: .module)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(YishiPalette.subtleFill, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if groups.hasManualTodayOrder {
                Button {
                    var calendar = calendar
                    calendar.timeZone = timeZone
                    withAnimation(.easeInOut(duration: 0.2)) {
                        engine.restoreAutomaticTodayTaskOrder(calendar: calendar)
                    }
                } label: {
                    Text("Restore automatic order", bundle: .module)
                }
                .font(.caption)
                .accessibilityIdentifier("task-restore-automatic-order")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-priority-header")
    }
}

struct PlanningPriorityRows<Row: View>: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    let engine: PomodoroEngine
    let groups: PlanningVisibleTaskGroups
    @ViewBuilder let row: (PlannedTaskEvaluation, Bool, Bool) -> Row

    var body: some View {
        let reorderableIDs = groups.today.filter { $0.task.deadline != nil }.map(\.id)
        ForEach(groups.today) { evaluation in
            let canReorder = reorderableIDs.count > 1 && reorderableIDs.contains(evaluation.id)
            row(evaluation, evaluation.id == groups.nextID, canReorder)
                .dropDestination(for: TodayTaskDrag.self, isEnabled: canReorder) { payloads, _ in
                    guard payloads.count == 1, let payload = payloads.first else { return }
                    move(payload.taskID, to: evaluation.id, in: reorderableIDs)
                }
        }
        ForEach(groups.undated) { evaluation in
            row(evaluation, evaluation.id == groups.nextID, false)
        }
    }

    private func move(_ source: UUID, to destination: UUID, in reorderableIDs: [UUID]) {
        var order = reorderableIDs
        guard source != destination, let fromIndex = order.firstIndex(of: source),
              let toIndex = order.firstIndex(of: destination) else { return }
        order.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
        withAnimation(.easeInOut(duration: 0.2)) {
            _ = engine.setTodayTaskOrder(order, calendar: localCalendar)
        }
    }

    private var localCalendar: Calendar {
        var calendar = calendar
        calendar.timeZone = timeZone
        return calendar
    }
}

struct TodayTaskDrag: Codable, Transferable {
    let taskID: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(
            contentType: UTType(exportedAs: "com.yepengfan.yishi.today-task-drag", conformingTo: .data)
        )
        .visibility(.ownProcess)
    }
}
