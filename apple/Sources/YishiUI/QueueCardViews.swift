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
                Text("本周时间预算总览")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Text(
                    "\(QueueFormatting.compactMinutes(summary.totalWeeklySpentMinutes)) / \(QueueFormatting.compactMinutes(summary.totalWeeklyTargetMinutes))"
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
                Text("活跃队列 \(summary.activeQueueCount) · 已达标 \(summary.metQueueCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                if let todayFreeMinutes {
                    Text("今日余暇 \(QueueFormatting.compactMinutes(todayFreeMinutes))")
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
    let evaluation: BudgetedQueueEvaluation
    let onOpenDetail: () -> Void
    let onCompleteHead: () -> Void
    let onLaunchFocus: () -> Void

    var body: some View {
        let accentColor = YishiPalette.queueAccent(for: evaluation.queue.accent)
        let isMet = evaluation.isBudgetMet

        VStack(alignment: .leading, spacing: 10) {
            headerSection(accentColor: accentColor, isMet: isMet)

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

            Divider()
                .overlay(YishiPalette.hairline)

            headItemSection(isMet: isMet)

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

                Text(QueueFormatting.cadencePillText(evaluation.queue.cadence))
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(YishiPalette.subtleFill, in: Capsule())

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
        .accessibilityLabel("打开队列 \(evaluation.queue.name)")
    }

    @ViewBuilder
    private func headItemSection(isMet: Bool) -> some View {
        if let head = evaluation.headItem {
            HStack(spacing: 10) {
                Button(action: onCompleteHead) {
                    Image(systemName: "circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("完成队头 \(head.title)")

                VStack(alignment: .leading, spacing: 2) {
                    Text(head.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(QueueFormatting.itemSpentLabel(for: head))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpenDetail)

                Button(action: onLaunchFocus) {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isMet ? Color.secondary : Color.primary)
                        .frame(width: 32, height: 32)
                        .background(YishiPalette.subtleFill, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("开始专注 \(head.title)")
            }
        } else {
            Button(action: onOpenDetail) {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle")
                        .font(.caption)
                    Text("队列暂无待推进内容 · 点击添加")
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
                Text(backlog > 0 ? "后排 \(backlog) 项" : "查看完整队列")
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看 \(evaluation.queue.name) 完整队列")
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
            Text("已完成「\(notice.itemTitle)」")
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("撤销", action: onUndo)
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(YishiPalette.focus)
                .accessibilityLabel("撤销完成 \(notice.itemTitle)")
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
