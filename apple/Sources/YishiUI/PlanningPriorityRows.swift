import SwiftUI
#if os(macOS)
import UniformTypeIdentifiers
#endif
import YishiCore

struct PlanningVisibleTaskGroups {
    let main: [PlannedTaskEvaluation]
    let today: [PlannedTaskEvaluation]
    let undated: [PlannedTaskEvaluation]
    let later: [PlannedTaskEvaluation]
    let hasManualTodayOrder: Bool

    /// Later tasks have their own page, so without others there is nothing to head.
    var hasHeader: Bool { !main.isEmpty }
    var nextID: UUID? { today.first?.id ?? undated.first?.id }

    /// The first task has a card of its own. All others share one.
    func place(of id: UUID) -> PlanningRowPlace {
        guard let index = main.firstIndex(where: { $0.id == id }), index > 0 else { return PlanningRowPlace() }
        return PlanningRowPlace(index: index - 1, count: main.count - 1)
    }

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
        if groups.hasHeader { header }
    }

    private var header: some View {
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
                #if os(iOS)
                // At accessibility text sizes this header is a list row, where a default button takes taps on the whole row.
                .buttonStyle(.borderless)
                #endif
                .accessibilityIdentifier("task-restore-automatic-order")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-priority-header")
    }
}

/// What stays above the rows of Tasks: a notice about the data, and the header. Without both it takes no room.
struct PlanningListHeader: View {
    @Environment(SyncMonitor.self) private var sync: SyncMonitor?

    let engine: PomodoroEngine
    let groups: PlanningVisibleTaskGroups
    let onBackToNext: () -> Void

    var body: some View {
        if isShown(sync: sync) {
            VStack(spacing: 10) {
                DataNoticeRow(engine: engine)
                    #if os(iOS)
                    .padding(.horizontal, 16)
                    #else
                    .padding(.trailing, 4)
                    #endif
                PlanningPriorityHeader(groups: groups, engine: engine, onBackToNext: onBackToNext)
                    #if os(iOS)
                    .padding(.horizontal, 20)
                    #endif
            }
        }
    }

    fileprivate func isShown(sync: SyncMonitor?) -> Bool {
        groups.hasHeader || DataNotice(storage: engine.storageStatus, sync: sync) != nil
    }
}

/// Keeps the header above the list while its rows scroll.
struct PlanningListHeaderBar: ViewModifier {
    @Environment(SyncMonitor.self) private var sync: SyncMonitor?

    let header: PlanningListHeader

    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .top, spacing: header.isShown(sync: sync) ? 10 : 0) {
            header
                #if os(iOS)
                // Rows scroll under the header. The screen's own background keeps them from showing through.
                .background(YishiPalette.canvasBackground)
                #endif
        }
    }
}

struct PlanningPriorityRows<Row: View>: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    let engine: PomodoroEngine
    let groups: PlanningVisibleTaskGroups
    @ViewBuilder let row: (PlannedTaskEvaluation, PlanningRowPlace, PlanningRowReorder) -> Row

    var body: some View {
        #if os(iOS)
        let todayIDs = groups.today.map(\.id)
        ForEach(groups.today) { evaluation in
            let canReorder = groups.canReorder(evaluation)
            row(evaluation, groups.place(of: evaluation.id), canReorder ? .inPlace : .none)
                .moveDisabled(!canReorder)
        }
        .onMove { sources, destination in
            engine.moveTodayTasks(
                sources.map { todayIDs[$0] },
                before: destination < todayIDs.count ? todayIDs[destination] : nil,
                calendar: localCalendar
            )
        }
        #else
        dropTargetRows
        #endif
        ForEach(groups.undated) { evaluation in
            row(evaluation, groups.place(of: evaluation.id), .none)
        }
    }

    #if os(macOS)
    private var dropTargetRows: some View {
        let reorderableIDs = groups.reorderableTodayIDs
        return ForEach(groups.today) { evaluation in
            let canReorder = groups.canReorder(evaluation)
            row(evaluation, groups.place(of: evaluation.id), canReorder ? .dragAndDrop : .none)
                .dropDestination(for: TodayTaskDrag.self, isEnabled: canReorder) { payloads, _ in
                    guard payloads.count == 1, let payload = payloads.first else { return }
                    move(payload.taskID, to: evaluation.id, in: reorderableIDs)
                }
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
    #endif

    private var localCalendar: Calendar {
        var calendar = calendar
        calendar.timeZone = timeZone
        return calendar
    }
}

extension PlanningVisibleTaskGroups {
    /// Today rows with a due date. Only these take part in the manual order.
    var reorderableTodayIDs: [UUID] { today.filter { $0.task.deadline != nil }.map(\.id) }

    func canReorder(_ evaluation: PlannedTaskEvaluation) -> Bool {
        let ids = reorderableTodayIDs
        return ids.count > 1 && ids.contains(evaluation.id)
    }
}

#if os(macOS)
struct TodayTaskDrag: Codable, Transferable {
    let taskID: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(
            contentType: UTType(exportedAs: "com.yepengfan.yishi.today-task-drag", conformingTo: .data)
        )
        .visibility(.ownProcess)
    }
}
#endif
