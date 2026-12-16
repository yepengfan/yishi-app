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

struct PlanningPriorityRows<Row: View>: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    let engine: PomodoroEngine
    let groups: PlanningVisibleTaskGroups
    @ViewBuilder let row: (PlannedTaskEvaluation, Bool) -> Row

    var body: some View {
        if !groups.today.isEmpty {
            HStack(spacing: 8) {
                Text("Today · \(groups.today.count)", bundle: .module)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if groups.hasManualTodayOrder {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            engine.restoreAutomaticTodayTaskOrder(calendar: localCalendar)
                        }
                    } label: {
                        Text("Restore automatic order", bundle: .module)
                    }
                    .font(.caption)
                    .accessibilityIdentifier("task-restore-automatic-order")
                }
            }
            .padding(.horizontal, 2)

            ForEach(groups.today) { evaluation in
                let content = row(evaluation, evaluation.id == groups.nextID)
                if groups.today.count > 1 {
                    content
                        .draggable(TodayTaskDrag(taskID: evaluation.id))
                        .dropDestination(for: TodayTaskDrag.self) { payloads, _ in
                            guard payloads.count == 1, let payload = payloads.first else { return }
                            move(payload.taskID, to: evaluation.id)
                        }
                } else {
                    content
                }
            }
        }
        ForEach(groups.undated) { evaluation in
            row(evaluation, evaluation.id == groups.nextID)
        }
    }

    private func move(_ source: UUID, to destination: UUID) {
        var order = groups.today.map(\.id)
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

private struct TodayTaskDrag: Codable, Transferable {
    let taskID: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(
            contentType: UTType(exportedAs: "com.yepengfan.yishi.today-task-drag", conformingTo: .data)
        )
        .visibility(.ownProcess)
    }
}
