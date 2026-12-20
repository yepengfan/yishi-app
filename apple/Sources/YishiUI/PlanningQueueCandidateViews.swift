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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Suggested queue items", bundle: .module)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Outside the radar", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.top, 10)

            ForEach(candidates) { candidate in
                PlanningQueueCandidateCard(
                    engine: engine, candidate: candidate,
                    onInspectQueue: { onInspectQueue(candidate.queue.id) },
                    onLaunchFocus: { onLaunchQueueFocus(candidate.queue.id) }
                )
            }
        }
    }
}

private struct PlanningQueueCandidateCard: View {
    let engine: PomodoroEngine
    let candidate: QueuePlanningCandidate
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
                        InProgressMark(accent: CompactTimerStyle.accent(for: engine, at: engine.currentDate))
                    }
                    Text(candidate.headItem.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func metadataRow(accentColor: Color, showsBudget: Bool) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 6, height: 6)
                Text(candidate.queue.name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(YishiPalette.subtleFill, in: Capsule())

            if showsBudget {
                Text(QueueFormatting.remainingBudgetLabel(for: candidate.evaluation))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    #if os(macOS)
                    .fixedSize(horizontal: true, vertical: false)
                    #endif
            }

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                Text("Full Queue", bundle: .module)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 8, weight: .semibold))
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            #if os(macOS)
            .fixedSize(horizontal: true, vertical: false)
            #endif
        }
        #if os(macOS)
        .lineLimit(1)
        #endif
    }
}
