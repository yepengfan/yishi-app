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
                        task: task, focusing: focusing, showsProgress: focusing && isCompact, usesColor: usesColor
                    )
                }
                .buttonStyle(.plain)
            }
            if focusing, !isCompact {
                TodayWidgetProgressLabel(font: TodayWidgetFont.detail, usesColor: usesColor)
            } else if let play {
                TodayWidgetPlayButton(task: task, style: play, usesColor: usesColor)
                    .hiddenInPlace(task.isDone)
            }
        }
    }
}

/// Takes the place of the list once every task of today is done.
struct TodayWidgetAllDoneView: View {
    let allDone: TodayWidgetTasks.AllDone
    let usesColor: Bool

    var body: some View {
        VStack(spacing: 0) {
            symbol
                .font(.system(size: 34))
                .widgetAccentable()
                .accessibilityHidden(true)
                // The symbols differ in height, and the words keep their place when the picture changes.
                .frame(height: 42)
                .padding(.bottom, 6)
            VStack(spacing: 1) {
                Text("All done", bundle: .module)
                    .font(TodayWidgetFont.title.weight(.semibold))
                if allDone.invitesToRest {
                    allDone.dayPart.invitation
                        .font(TodayWidgetFont.detail)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var symbol: some View {
        let image = Image(systemName: allDone.dayPart.symbolName)
        if allDone.dayPart == .night {
            image.symbolRenderingMode(.hierarchical).foregroundStyle(usesColor ? YishiPalette.overrun : .primary)
        } else {
            image.symbolRenderingMode(.monochrome).foregroundStyle(usesColor ? YishiPalette.focus : .primary)
        }
    }
}

extension TodayWidgetTasks.AllDone.DayPart {
    var symbolName: String {
        switch self {
        case .morning: "sun.max.fill"
        case .afternoon: "cup.and.saucer.fill"
        case .evening: "sun.horizon.fill"
        case .night: "moon.stars.fill"
        }
    }

    var invitation: Text {
        switch self {
        case .morning: Text("The day is yours", bundle: .module)
        case .afternoon: Text("Take a breather", bundle: .module)
        case .evening: Text("Enjoy your evening", bundle: .module)
        case .night: Text("Rest well tonight", bundle: .module)
        }
    }
}

private struct TodayWidgetTaskLabel: View {
    let task: TaskWidgetItem
    let focusing: Bool
    /// The medium size puts "In progress" beside the dots, so the title keeps the full width.
    let showsProgress: Bool
    let usesColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: task.title)
                .font(TodayWidgetFont.title.weight(.semibold))
                .widgetTaskTitle(isDone: task.isDone)
                .lineLimit(1)
                .privacySensitive()
            HStack(spacing: 6) {
                TaskWidgetEffort(task: task, focusing: focusing, usesColor: usesColor, diameter: 8)
                    .layoutPriority(1)
                // The circle checks one step at a time, so its result has to be visible.
                if let checklist = task.checklist {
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
