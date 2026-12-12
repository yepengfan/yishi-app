#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

/// Native status item and quick task panel, shared by both macOS hosts.
public struct YishiMenuBar: Scene {
    private let engine: PomodoroEngine
    private let navigation: YishiMacWindowNavigation
    @State private var readout = MenuBarTimerReadout()

    public init(engine: PomodoroEngine, navigation: YishiMacWindowNavigation) {
        self.engine = engine
        self.navigation = navigation
    }

    public var body: some Scene {
        MenuBarExtra {
            YishiMenuBarPanel(engine: engine, navigation: navigation, readout: readout)
        } label: {
            YishiMenuBarTimerLabel(engine: engine, readout: readout)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
@Observable
private final class MenuBarTimerReadout {
    var text: String?
}

/// Compact live timer label shared by the macOS MenuBarExtra host targets.
public struct YishiMenuBarTimerLabel: View {
    private let engine: PomodoroEngine
    @State private var readout: MenuBarTimerReadout

    private struct RefreshKey: Equatable {
        let phase: PomodoroPhase
        let sessionID: UUID?
    }

    public init(engine: PomodoroEngine) {
        self.init(engine: engine, readout: MenuBarTimerReadout())
    }

    fileprivate init(engine: PomodoroEngine, readout: MenuBarTimerReadout) {
        self.engine = engine
        _readout = State(initialValue: readout)
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "timer")
            if engine.phase != .ready, let text = readout.text {
                Text(text)
                    .monospacedDigit()
            }
        }
        // A TimelineView inside the MenuBarExtra label can trigger a status-item redraw loop.
        .task(id: RefreshKey(phase: engine.phase, sessionID: engine.activeSession?.sessionID)) {
            while !Task.isCancelled {
                let now = engine.currentDate
                engine.tick(at: now)
                readout.text = engine.menuBarCompactTimeText(at: now)
                guard engine.phase != .ready else { return }
                do {
                    try await Task.sleep(for: .seconds(MenuBarTimerRefresh.delayToNextSecond(after: engine.currentDate)))
                } catch {
                    return
                }
            }
        }
    }
}

private struct YishiMenuBarPanel: View {
    @Environment(\.locale) private var locale
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let engine: PomodoroEngine
    let navigation: YishiMacWindowNavigation
    let readout: MenuBarTimerReadout

    @State private var completing: [CompletingRow] = []
    @State private var switchTaskID: UUID?
    @State private var confirmingSwitch = false
    @FocusState private var focusedButton: TaskButton?

    private struct CompletingRow {
        let entry: MenuBarDueTask
        let position: Int
    }

    private enum TaskButton: Hashable {
        case complete(UUID)
        case start(UUID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let phase = engine.phase
            if phase != .ready {
                timerSection(phase)
                Divider()
            }

            TimelineView(.everyMinute) { _ in
                let calendar = Calendar.current
                dueSection(engine.menuBarDueTasks(calendar: calendar), calendar: calendar)
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 338)
        .confirmationDialog(
            Text("Switch timers?", bundle: .module),
            isPresented: $confirmingSwitch,
            titleVisibility: .visible,
            presenting: switchTaskID
        ) { taskID in
            Button(String(localized: "End Session and Switch", bundle: .module)) {
                engine.startMenuBarTimer(for: taskID, replacingActive: true)
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { _ in
            Text("Your time on the current item will be recorded.", bundle: .module)
        }
    }

    private func dueSection(_ due: [MenuBarDueTask], calendar: Calendar) -> some View {
        let entries = visibleEntries(due)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Due Today", bundle: .module)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(due.count) due tasks", bundle: .module)
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)

            if entries.isEmpty {
                Text("Nothing due today", bundle: .module)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(entries, id: \.task.id) { entry in
                    taskRow(entry, calendar: calendar, entries: entries)
                }
                if due.count > 8 {
                    Button(String(localized: "\(due.count - 8) more…", bundle: .module), action: showTasks)
                        .controlSize(.small)
                }
            }
        }
        .focusSection()
    }

    private func visibleEntries(_ due: [MenuBarDueTask]) -> [MenuBarDueTask] {
        var entries = Array(due.prefix(8))
        for row in completing.sorted(by: { $0.position < $1.position }) where !entries.contains(where: {
            $0.task.id == row.entry.task.id
        }) {
            entries.insert(row.entry, at: min(row.position, entries.count))
        }
        return Array(entries.prefix(8))
    }

    private func taskRow(_ entry: MenuBarDueTask, calendar: Calendar, entries: [MenuBarDueTask]) -> some View {
        let task = entry.task
        let isCompleting = completing.contains { $0.entry.task.id == task.id }
        let isTiming = engine.activeTimerTarget == .task(task.id)
        return HStack(spacing: 8) {
            Button {
                complete(entry, position: entries.firstIndex { $0.task.id == task.id } ?? 0)
            } label: {
                TaskCompletionCircle(completed: isCompleting)
            }
            .buttonStyle(.plain)
            .disabled(isCompleting)
            .focusable(!isCompleting, interactions: .edit)
            .accessibilityLabel(String(localized: "Mark \(task.title) complete", bundle: .module))
            .accessibilityIdentifier("menu-task-complete-\(task.id)")
            .focused($focusedButton, equals: .complete(task.id))

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .lineLimit(1)
                    .strikethrough(isCompleting)
                    .foregroundStyle(isCompleting ? .secondary : .primary)
                subtitle(for: entry, calendar: calendar)
                    .font(.caption)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isTiming {
                let time = readout.text ?? engine.displayTimeText()
                Text(time)
                    .monospacedDigit()
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(YishiPalette.focus)
                    .accessibilityLabel(String(localized: "Focus Timer", bundle: .module))
                    .accessibilityValue(time)
                    .accessibilityIdentifier("menu-task-timer-\(task.id)")
            } else if !isCompleting {
                Button {
                    startTimer(for: task.id)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.semibold))
                        .frame(width: 16, height: 14)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .focusable(interactions: .edit)
                .accessibilityLabel(String(localized: "Start timer for \(task.title)", bundle: .module))
                .accessibilityIdentifier("menu-task-start-\(task.id)")
                .focused($focusedButton, equals: .start(task.id))
            }
        }
        .frame(minHeight: 39)
        .onMoveCommand { direction in moveFocus(direction, from: task.id, rows: entries) }
    }

    @ViewBuilder
    private func subtitle(for entry: MenuBarDueTask, calendar: Calendar) -> some View {
        let date = entry.dueDate
        let day = PlanningFormatting.taskDayLabel(date, relativeTo: engine.currentDate, calendar: calendar, locale: locale)
        let time = PlanningFormatting.taskTimeLabel(date, calendar: calendar, locale: locale)
        let due = entry.task.isDueAllDay ? String(localized: "All day", bundle: .module) : time
        HStack(spacing: 4) {
            if entry.isOverdue {
                let overdue = entry.task.isDueAllDay
                    ? String(localized: "Overdue · \(day)", bundle: .module)
                    : String(localized: "Overdue · \(day) \(time)", bundle: .module)
                Text(overdue)
                    .foregroundStyle(YishiPalette.overdue)
            } else {
                Text(due)
                    .foregroundStyle(.secondary)
            }
            if let recurrence = entry.task.recurrence {
                Text("·").accessibilityHidden(true)
                Text(TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale))
            }
        }
        .foregroundStyle(.secondary)
    }

    private func complete(_ entry: MenuBarDueTask, position: Int) {
        guard engine.completeTask(entry.task.id) != nil else { return }
        if let notice = engine.pendingUndoCompletion, notice.taskID == entry.task.id {
            engine.dismissPendingUndoCompletion(id: notice.id)
        }
        completing.append(CompletingRow(entry: entry, position: position))
        Task {
            do {
                try await Task.sleep(for: .milliseconds(950))
            } catch {
                return
            }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                completing.removeAll { $0.entry.task.id == entry.task.id }
            }
        }
    }

    private func startTimer(for taskID: UUID) {
        guard engine.startMenuBarTimer(for: taskID) == .requiresConfirmation else { return }
        switchTaskID = taskID
        confirmingSwitch = true
    }

    private func moveFocus(_ direction: MoveCommandDirection, from id: UUID, rows: [MenuBarDueTask]) {
        guard let position = rows.firstIndex(where: { $0.task.id == id }) else { return }
        switch direction {
        case .left: focusedButton = .complete(id)
        case .right:
            if engine.activeTimerTarget != .task(id) { focusedButton = .start(id) }
        case .up, .down:
            let next = direction == .up ? rows[..<position].reversed().map(\.task.id)
                : rows.dropFirst(position + 1).map(\.task.id)
            guard let target = next.first(where: { candidate in
                !completing.contains { $0.entry.task.id == candidate }
            }) else { return }
            focusedButton = focusedButton == .start(id) && engine.activeTimerTarget != .task(target)
                ? .start(target) : .complete(target)
        default: break
        }
    }

    private var footer: some View {
        HStack {
            Button(action: showTasks) {
                footerLabel(String(localized: "Open Next", bundle: .module), shortcut: "⌘O")
            }
            .keyboardShortcut("o")
            Spacer()
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                footerLabel(String(localized: "Quit", bundle: .module), shortcut: "⌘Q")
            }
            .keyboardShortcut("q")
        }
        .controlSize(.small)
        .focusSection()
    }

    private func footerLabel(_ title: String, shortcut: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Text(verbatim: shortcut)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private func showTasks() {
        navigation.requestedTasks = true
        dismiss()
        openWindow(id: YishiMacWindowNavigation.windowID)
        NSApplication.shared.activate()
    }

    private func timerSection(_ phase: PomodoroPhase) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let target = engine.currentFocusTarget {
                Text(target.title)
                    .font(.headline)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(readout.text ?? engine.displayTimeText())
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(phase == .overrun ? YishiPalette.overrun : .primary)
                    .monospacedDigit()
                    .accessibilityIdentifier("menu-timer-readout")
                Text(timerState(phase))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) { timerActions(phase) }
                VStack(alignment: .leading, spacing: 4) { timerActions(phase) }
            }
            .controlSize(.small)
        }
        .focusSection()
    }

    private func timerState(_ phase: PomodoroPhase) -> String {
        switch phase {
        case .ready: ""
        case .focusing: String(localized: "Time left", bundle: .module)
        case .paused: String(localized: "Paused", bundle: .module)
        case .overrun: String(localized: "Overtime", bundle: .module)
        case .breakTime: String(localized: "Break", bundle: .module)
        }
    }

    @ViewBuilder
    private func timerActions(_ phase: PomodoroPhase) -> some View {
        switch phase {
        case .ready:
            EmptyView()
        case .focusing, .paused:
            if phase == .paused {
                Button(String(localized: "Resume", bundle: .module), action: engine.resumeFocus)
            } else {
                Button(String(localized: "Pause", bundle: .module), action: engine.pauseFocus)
            }
            Button(String(localized: "Complete Session", bundle: .module)) {
                engine.finishSession(outcome: .completed)
            }
            Button(String(localized: "Log as Interrupted", bundle: .module)) {
                engine.finishSession(outcome: .interrupted)
            }
        case .overrun:
            Button(String(localized: "Log and Start a \(FocusText.minutes(Int(BreakContext.defaultDurationSeconds / 60))) Break", bundle: .module)) {
                engine.logAndStartBreak()
            }
            Button(String(localized: "Log & Complete Task", bundle: .module)) {
                engine.logAndCompleteTask()
            }
            Button(String(localized: "Log & Continue Focus", bundle: .module)) {
                engine.logAndContinueFocus()
            }
        case .breakTime:
            Button(String(localized: "Start Next Focus", bundle: .module)) {
                engine.startFocus()
            }
            Button(String(localized: "Skip Break", bundle: .module)) {
                engine.skipBreak()
            }
        }
    }
}
#endif
