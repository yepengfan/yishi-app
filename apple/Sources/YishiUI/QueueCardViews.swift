import SwiftUI
import YishiCore

/// Every focus minute of this week in queues with a time budget, on one line with one bar.
struct QueueWeekOverview: View {
    let summary: WeeklyQueueBudgetSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            QueueStatLine {
                Text("This Week", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } stat: {
                Text(FocusText.budgetProgress(
                    spent: summary.totalWeeklySpentMinutes, target: summary.totalWeeklyTargetMinutes
                ))
                .font(.subheadline.weight(.semibold).monospacedDigit())
            }
            QueueProgressBar(
                progress: summary.progress,
                fillColor: summary.progress >= 1.0 ? YishiPalette.quadrantQ2Accent : YishiPalette.focus,
                height: 6
            )
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("queue-week-overview")
    }
}

/// A name with a number at the end of the line. At accessibility text sizes the number gets its own line.
private struct QueueStatLine<Name: View, Stat: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let name: Name
    @ViewBuilder let stat: Stat

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            name.frame(maxWidth: .infinity, alignment: .leading)
            stat.layoutPriority(1)
        }
    }
}

/// A queue with its name, its progress and its first item. The line with the name opens the queue.
struct QueueCardRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let engine: PomodoroEngine
    let evaluation: BudgetedQueueEvaluation
    let onOpenDetail: () -> Void
    let onOpenHead: (QueueItem) -> Void
    let onCompleteHead: () -> Void
    let onLaunchFocus: (QueueItem) -> Void

    /// One line leaves only a few letters at accessibility text sizes.
    private var titleLines: Int? { dynamicTypeSize.isAccessibilitySize ? nil : 1 }

    var body: some View {
        let accentColor = YishiPalette.queueAccent(for: evaluation.queue.accent)
        let isMet = evaluation.isBudgetMet

        VStack(alignment: .leading, spacing: 10) {
            headerSection(accentColor: accentColor, isMet: isMet)

            if evaluation.queue.hasBudget, !isMet {
                QueueProgressBar(progress: evaluation.cycleProgress, fillColor: accentColor, height: 4)
                    // The number above says the same.
                    .accessibilityHidden(true)
            }

            headItemSection
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .opacity(isMet ? 0.78 : 1.0)
    }

    private func headerSection(accentColor: Color, isMet: Bool) -> some View {
        Button(action: onOpenDetail) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 8, height: 8)

                QueueStatLine {
                    Text(evaluation.queue.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(titleLines)
                } stat: {
                    HStack(spacing: 3) {
                        if isMet {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.bold))
                        }
                        Text(QueueFormatting.cardStatText(for: evaluation))
                            .font(.caption.weight(isMet ? .semibold : .medium).monospacedDigit())
                    }
                    .foregroundStyle(isMet ? YishiPalette.quadrantQ2Accent : .secondary)
                }

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Open queue \(evaluation.queue.name)", bundle: .module))
        .accessibilityValue(QueueFormatting.cardStatText(for: evaluation))
        .accessibilityIdentifier("queue-open-\(evaluation.queue.id)")
    }

    @ViewBuilder
    private var headItemSection: some View {
        if let head = evaluation.headItem {
            let target = TimerTarget.queueItem(queueID: evaluation.queue.id, itemID: head.id)
            HStack(spacing: 10) {
                Button(action: onCompleteHead) {
                    TaskCompletionCircle(completed: false)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Complete first item, \(head.title)", bundle: .module))

                Button { onOpenHead(head) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                            if engine.presentedTimerTarget == target {
                                InProgressMark(engine: engine, now: engine.currentDate)
                            }
                            Text(head.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(titleLines)
                        }

                        TaskNextStepLine(item: head)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("queue-head-details-\(head.id)")

                TimerRowButton(
                    engine: engine, target: target, title: head.title,
                    identifier: "queue-head-timer-\(head.id)", onOpen: { onLaunchFocus(head) }
                )
            }
        } else {
            Button(action: onOpenDetail) {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle")
                        .font(.caption)
                    Text("Queue is empty · Tap to add", bundle: .module)
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Thin native capsule progress track used in Queue summary and queue cards.
struct QueueProgressBar: View {
    let progress: Double
    let fillColor: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(1.0, max(0.0, progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(YishiPalette.subtleFill)

                if clamped > 0 {
                    Capsule()
                        .fill(fillColor)
                        .frame(width: max(height, proxy.size.width * clamped))
                }
            }
        }
        .frame(height: height)
    }
}
