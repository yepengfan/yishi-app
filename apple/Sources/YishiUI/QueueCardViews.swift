import SwiftUI
import YishiCore

/// Layout constants shared by Queue views and geometry tests.
public enum QueueScreenLayout {
    /// Generous trailing clearance on iOS so the native Contacts A-Z section index rail never
    /// collides with queue card play buttons or budget readouts.
    public static let iOSCardTrailingInset: CGFloat = 28
    public static let cardLeadingInset: CGFloat = 16
    public static let macOSCardHorizontalInset: CGFloat = 20
}

/// Top unified weekly budget summary card rolling up both weekly and daily queues.
struct QueueWeeklySummaryCard: View {
    let summary: WeeklyQueueBudgetSummary
    let todayFreeMinutes: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Weekly time budget", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Text(
                    String(localized: "\(QueueFormatting.compactMinutes(summary.totalWeeklySpentMinutes)) / \(QueueFormatting.compactMinutes(summary.totalWeeklyTargetMinutes))", bundle: .module)
                )
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
            }

            QueueProgressBar(
                progress: summary.progress,
                fillColor: summary.progress >= 1.0 ? YishiPalette.quadrantQ2Accent : YishiPalette.focus,
                height: 6
            )

            HStack(spacing: 12) {
                Text("Active: \(summary.activeQueueCount) · Met: \(summary.metQueueCount)", bundle: .module)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                if let todayFreeMinutes {
                    Text("Free today: \(QueueFormatting.compactMinutes(todayFreeMinutes))", bundle: .module)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(YishiPalette.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(YishiPalette.hairline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// Low-cognitive-load queue card exposing strictly the single head item plus quiet budget status.
struct QueueCardRow: View {
    let engine: PomodoroEngine
    let evaluation: BudgetedQueueEvaluation
    let onOpenDetail: () -> Void
    let onOpenHead: (QueueItem) -> Void
    let onCompleteHead: () -> Void
    let onLaunchFocus: (QueueItem) -> Void

    var body: some View {
        let accentColor = YishiPalette.queueAccent(for: evaluation.queue.accent)
        let isMet = evaluation.isBudgetMet

        VStack(alignment: .leading, spacing: 10) {
            headerSection(accentColor: accentColor, isMet: isMet)

            if evaluation.queue.hasBudget {
                VStack(alignment: .leading, spacing: 4) {
                    QueueProgressBar(
                        progress: evaluation.cycleProgress,
                        fillColor: isMet ? YishiPalette.quadrantQ2Accent : accentColor,
                        height: 4
                    )

                    if let rollup = QueueFormatting.dailyWeeklyRollupText(for: evaluation) {
                        Text(rollup)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()
                .overlay(YishiPalette.hairline)

            headItemSection

            footerSection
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

                Text(evaluation.queue.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if evaluation.queue.hasBudget {
                    Text(QueueFormatting.cadencePillText(evaluation.queue.cadence))
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(YishiPalette.subtleFill, in: Capsule())
                }

                Spacer(minLength: 6)

                if isMet {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                        Text(QueueFormatting.cycleStatText(for: evaluation))
                            .font(.caption.weight(.semibold).monospacedDigit())
                    }
                    .foregroundStyle(YishiPalette.quadrantQ2Accent)
                } else {
                    Text(QueueFormatting.cycleStatText(for: evaluation))
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Open queue \(evaluation.queue.name)", bundle: .module))
        .accessibilityValue(QueueFormatting.cycleStatText(for: evaluation))
    }

    @ViewBuilder
    private var headItemSection: some View {
        if let head = evaluation.headItem {
            let target = TimerTarget.queueItem(queueID: evaluation.queue.id, itemID: head.id)
            HStack(spacing: 10) {
                Button(action: onCompleteHead) {
                    Image(systemName: "circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Complete first item, \(head.title)", bundle: .module))

                Button { onOpenHead(head) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        VStack(alignment: .leading, spacing: InProgressMark.titleSpacing) {
                            if engine.presentedTimerTarget == target {
                                InProgressMark(accent: CompactTimerStyle.accent(for: engine, at: engine.currentDate))
                            }
                            Text(head.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }

                        Text(QueueFormatting.itemSpentLabel(for: head))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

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

    private var footerSection: some View {
        Button(action: onOpenDetail) {
            HStack(spacing: 4) {
                let backlog = evaluation.queue.backlogCount
                Text(backlog > 0 ? String(localized: "\(backlog) more items", bundle: .module) : String(localized: "View full queue", bundle: .module))
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "View the full \(evaluation.queue.name) queue", bundle: .module))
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

/// Lightweight 3.5-second frosted undo toast shown after completing a queue head item.
struct QueueUndoToastPill: View {
    let notice: CompletedQueueItemUndoNotice
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text("Completed “\(notice.itemTitle)”", bundle: .module)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(String(localized: "Undo", bundle: .module), action: onUndo)
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(YishiPalette.focus)
                .accessibilityLabel(String(localized: "Undo completion of \(notice.itemTitle)", bundle: .module))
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
