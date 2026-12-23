import SwiftUI
import WidgetKit
import YishiCore
import YishiUI

struct TodayWidgetTaskRow: View {
    let task: TaskWidgetItem
    let focusing: Bool
    let isCompact: Bool
    let play: TodayWidgetPlayButton.Style?
    let usesColor: Bool

    var body: some View {
        HStack(spacing: 5) {
            TaskWidgetCompleteButton(task: task, compact: false)
                .padding(.leading, -4)
            if let destination = TaskWidgetLink.tasks(task.id) {
                Link(destination: destination) {
                    TodayWidgetTaskLabel(
                        title: Text(verbatim: task.title).font(TodayWidgetFont.title.weight(.semibold)),
                        effort: task.effort, checklist: task.checklist, focusing: focusing,
                        showsProgress: focusing && isCompact, usesColor: usesColor
                    )
                }
                .buttonStyle(.plain)
            }
            if focusing, !isCompact {
                TodayWidgetProgressLabel(font: TodayWidgetFont.detail, usesColor: usesColor)
            } else if let play {
                TodayWidgetPlayButton(task: task, style: play, usesColor: usesColor)
            }
        }
    }
}

struct TodayWidgetDoneRow: View {
    let task: TaskWidgetSnapshot.DoneTask
    let usesColor: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .padding(.leading, -4)
                .accessibilityLabel(Text("Completed", bundle: .module))
            if let destination = TaskWidgetLink.tasks(task.id) {
                Link(destination: destination) {
                    TodayWidgetTaskLabel(
                        title: Text(verbatim: task.title).font(TodayWidgetFont.title).strikethrough(),
                        effort: task.effort, checklist: nil, focusing: false, showsProgress: false, usesColor: usesColor
                    )
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct TodayWidgetTaskLabel: View {
    let title: Text
    let effort: [EffortPip.Kind]
    let checklist: TaskWidgetItem.Checklist?
    let focusing: Bool
    /// The medium size puts "In progress" beside the dots, so the title keeps the full width.
    let showsProgress: Bool
    let usesColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .lineLimit(1)
                .privacySensitive()
            HStack(spacing: 6) {
                TaskWidgetEffort(effort: effort, focusing: focusing, usesColor: usesColor, diameter: 8)
                    .layoutPriority(1)
                // The circle checks one step at a time, so its result has to be visible.
                if let checklist {
                    Text("\(checklist.done)/\(checklist.total)", bundle: .module)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .accessibilityLabel(Text("Steps done: \(checklist.done)/\(checklist.total)", bundle: .module))
                }
                if showsProgress {
                    TodayWidgetProgressLabel(font: .caption2, usesColor: usesColor)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct TodayWidgetProgressLabel: View {
    let font: Font
    let usesColor: Bool

    var body: some View {
        Text("In progress", bundle: .module)
            .font(font.weight(.semibold))
            .foregroundStyle(usesColor ? YishiPalette.focus : .primary)
            .fixedSize()
            .widgetAccentable()
    }
}

struct TodayWidgetPlayButton: View {
    enum Style { case filled, outlined }

    let task: TaskWidgetItem
    let style: Style
    let usesColor: Bool

    var body: some View {
        Button(intent: StartWidgetTaskIntent(taskID: task.id)) {
            symbol
                .font(.system(size: 28))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
                .widgetAccentable()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Start focus on \(task.title)", bundle: .module))
        .accessibilityIdentifier("widget-task-start")
    }

    @ViewBuilder
    private var symbol: some View {
        let tint = usesColor ? YishiPalette.focus : .primary
        switch style {
        case .filled:
            Image(systemName: "play.circle.fill").foregroundStyle(tint)
        case .outlined:
            Image(systemName: "play.circle")
                .fontWeight(.light)
                .symbolRenderingMode(.palette)
                .foregroundStyle(tint, .tertiary)
        }
    }
}
