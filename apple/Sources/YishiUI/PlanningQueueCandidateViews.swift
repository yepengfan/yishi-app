import SwiftUI
import YishiCore

struct PlanningQueueCandidateSection: View {
    let engine: PomodoroEngine
    let calendarController: CalendarTimelineController?
    let now: Date
    let onInspectQueue: (UUID) -> Void
    let onLaunchFocus: (TimerTarget) -> Void

    var body: some View {
        let freeMinutes: Int? = if let calendarController, calendarController.authorizationState == .fullAccess {
            BudgetedQueueEngine.todayFreeMinutes(now: now, busyEvents: engine.visibleBusyEvents(from: calendarController.events))
        } else {
            nil
        }
        let candidates = engine.planningQueueCandidates(at: now, todayFreeMinutes: freeMinutes, maxCount: 2)
        if !candidates.isEmpty {
            PlanningQueueCandidatesSection(engine: engine, candidates: candidates, onInspectQueue: onInspectQueue) { queueID in
                if let item = engine.queues.first(where: { $0.id == queueID })?.headItem {
                    onLaunchFocus(.queueItem(queueID: queueID, itemID: item.id))
                }
            }
            .id(PlanningScrollTarget.candidates)
            .planningListRow()
        }
    }
}

/// Subtle Planning-tab section surfacing up to two queue heads outside the radar.
struct PlanningQueueCandidatesSection: View {
    let engine: PomodoroEngine
    let candidates: [QueuePlanningCandidate]
    let onInspectQueue: (UUID) -> Void
    let onLaunchQueueFocus: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Suggested queue items", bundle: .module)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.top, 10)
                .padding(.bottom, 8)

            ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                PlanningQueueCandidateRow(
                    engine: engine, candidate: candidate,
                    place: PlanningRowPlace(index: index, count: candidates.count),
                    onInspectQueue: { onInspectQueue(candidate.queue.id) },
                    onLaunchFocus: { onLaunchQueueFocus(candidate.queue.id) }
                )
            }
        }
    }
}

private struct PlanningQueueCandidateRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let engine: PomodoroEngine
    let candidate: QueuePlanningCandidate
    let place: PlanningRowPlace
    let onInspectQueue: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let accentColor = YishiPalette.queueAccent(for: candidate.queue.accent)
        let target = TimerTarget.queueItem(queueID: candidate.queue.id, itemID: candidate.headItem.id)
        let isRunning = engine.presentedTimerTarget == target

        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                #if os(macOS)
                ViewThatFits(in: .horizontal) {
                    metadataRow(accentColor: accentColor, showsBudget: true)
                    metadataRow(accentColor: accentColor, showsBudget: !candidate.queue.hasBudget)
                }
                #else
                metadataRow(accentColor: accentColor, showsBudget: true)
                #endif

                VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                    if isRunning {
                        InProgressMark(engine: engine, now: engine.currentDate)
                    }
                    Text(candidate.headItem.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }

                TaskNextStepLine(item: candidate.headItem)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onInspectQueue)

            if isRunning {
                TimerRowButton(
                    engine: engine, target: target, title: candidate.headItem.title,
                    identifier: "planning-queue-timer-\(candidate.headItem.id)", onOpen: onLaunchFocus
                )
            } else {
                RowPlayButton(
                    label: Text("Start focusing on \(candidate.headItem.title) in \(candidate.queue.name)", bundle: .module),
                    action: onLaunchFocus
                )
            }
        }
        .padding(.horizontal, PlanningRowPlace.horizontalPadding)
        .padding(.vertical, 11)
        .planningCard(place)
        .accessibilityElement(children: .contain)
    }

    private func metadataRow(accentColor: Color, showsBudget: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Button(action: onInspectQueue) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 6, height: 6)
                    Text(candidate.queue.name)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.forward")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(YishiPalette.subtleFill, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Open queue \(candidate.queue.name)", bundle: .module))
            .accessibilityIdentifier("planning-queue-open-\(candidate.queue.id)")

            if showsBudget {
                Text(QueueFormatting.remainingBudgetLabel(for: candidate.evaluation))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    #if os(macOS)
                    .fixedSize(horizontal: true, vertical: false)
                    #endif
            }
        }
        #if os(macOS)
        .lineLimit(1)
        #endif
    }
}
