#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

/// Native status item and quick task panel, shared by both macOS hosts.
public struct YishiMenuBar: Scene {
    private let engine: PomodoroEngine
    private let navigation: YishiMacWindowNavigation
    private let reminders: TaskReminderCoordinator?
    @State private var readout = MenuBarTimerReadout()

    public init(
        engine: PomodoroEngine, navigation: YishiMacWindowNavigation, reminders: TaskReminderCoordinator? = nil
    ) {
        self.engine = engine
        self.navigation = navigation
        self.reminders = reminders
    }

    public var body: some Scene {
        MenuBarExtra {
            YishiMenuBarPanel(engine: engine, navigation: navigation, readout: readout)
        } label: {
            MenuBarReminderWindow(reminders: reminders) {
                YishiMenuBarTimerLabel(engine: engine, readout: readout)
                    .modifier(PresentMainWindowOnFirstActivation())
            }
        }
        .menuBarExtraStyle(.window)
    }
}

private struct PresentMainWindowOnFirstActivation: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @State private var handledActivation = false

    func body(content: Content) -> some View {
        content
            .task { presentIfNeeded() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                presentIfNeeded()
            }
    }

    private func presentIfNeeded() {
        guard NSApplication.shared.isActive, !handledActivation else { return }
        handledActivation = true
        let id = YishiMacWindowNavigation.windowID
        // The menu bar scene can start on its own. Preserve a main window SwiftUI already restored.
        guard !NSApplication.shared.windows.contains(where: { $0.identifier?.rawValue == id }) else { return }
        openWindow(id: id)
    }
}

private struct MenuBarReminderWindow<Label: View>: View {
    @Environment(\.openWindow) private var openWindow
    let reminders: TaskReminderCoordinator?
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .onChange(of: reminders?.requestToReveal, initial: true) { _, reveal in
                guard reveal != nil else { return }
                openWindow(id: YishiMacWindowNavigation.windowID)
                NSApplication.shared.activate()
            }
    }
}

@MainActor
@Observable
private final class MenuBarTimerReadout {
    var text: String?
    var progress = 0.0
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
            Image(systemName: engine.breakContext == nil ? "timer" : "cup.and.saucer")
                .accessibilityLabel(engine.phase == .breakOver
                    ? String(localized: "Break over", bundle: .module)
                    : String(localized: "Focus Timer", bundle: .module))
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
                readout.progress = engine.phase == .overrun ? 1 : 1 - engine.ringProgress(at: now)
                guard engine.phase != .ready && engine.phase != .breakOver else { return }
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

    @State private var hoveredTask: UUID?
    @State private var completing: [CompletingRow] = []
    @State private var switchTaskID: UUID?
    @State private var confirmingSwitch = false
    @FocusState private var focusedButton: TaskButton?

    private let supportingText = Color.primary.opacity(0.62)
    private let taskRowHeight: CGFloat = 36

    private struct CompletingRow {
        let entry: MenuBarDueTask
        let position: Int
    }

    private enum TaskButton: Hashable {
        case complete(UUID)
        case start(UUID)

        var taskID: UUID {
            switch self {
            case .complete(let id), .start(let id): id
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.everyMinute) { _ in
                let calendar = Calendar.current
                let selection = engine.menuBarTaskSelection(calendar: calendar)
                VStack(spacing: 0) {
                    if engine.phase != .ready {
                        timerCard(engine.phase)
                    } else {
                        nextCard(selection.next, calendar: calendar)
                    }
                    Divider().padding(.horizontal, 12)
                    remainingSection(selection.remaining, calendar: calendar)
                }
            }
            Divider()
            footer
        }
        .frame(width: 320)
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

    private func nextCard(_ entry: MenuBarDueTask?, calendar: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caption(String(localized: "Next task", bundle: .module))
            if let entry {
                Text(entry.task.title)
                    .font(.headline)
                    .lineLimit(2)
                    .accessibilityIdentifier("menu-next-title")
                HStack(spacing: 6) {
                    if entry.isOverdue {
                        Text(dueLabel(entry, calendar: calendar))
                            .foregroundStyle(YishiPalette.overdue)
                        Text(verbatim: "·").accessibilityHidden(true)
                    }
                    let minutes = max(1, Int(engine.estimate(for: entry.task).remainingMinutes.rounded(.up)))
                    Text("Est. \(FocusText.minutes(minutes))", bundle: .module)
                    Spacer(minLength: 2)
                    iconButton("checkmark", label: completionLabel(entry.task)) {
                        complete(entry, position: nil)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("menu-next-complete")
                    iconButton("play.fill", label: startLabel(entry.task)) {
                        startTimer(for: entry.task.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(YishiPalette.focus)
                    .accessibilityIdentifier("menu-next-start")
                }
                .font(.caption)
                .foregroundStyle(supportingText)
                .monospacedDigit()
                .padding(.top, 3)
            } else {
                Text("Nothing due today", bundle: .module)
                    .font(.headline)
                    .padding(.bottom, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .focusSection()
    }

    private func timerCard(_ phase: PomodoroPhase) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caption(timerState(phase))
            if let target = engine.currentFocusTarget {
                Text(target.title)
                    .font(.headline)
                    .lineLimit(2)
                    .accessibilityIdentifier("menu-current-title")
            }
            HStack(spacing: 7) {
                Text(readout.text ?? engine.displayTimeText())
                    .font(.system(size: 28, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(phase == .paused ? .secondary : .primary)
                    .accessibilityIdentifier("menu-timer-readout")
                Spacer()
                timerActions(phase)
                    .buttonStyle(.bordered)
            }
            .padding(.top, 3)
            ProgressView(value: readout.progress)
                .progressViewStyle(.linear)
                .controlSize(.mini)
                .scaleEffect(x: 1, y: 0.6)
                .tint(YishiPalette.focus)
                .accessibilityLabel(Text("Timer progress", bundle: .module))
                .padding(.top, 3)
        }
        .padding(12)
        .focusSection()
    }

    private func timerState(_ phase: PomodoroPhase) -> String {
        switch phase {
        case .ready, .focusing: String(localized: "Focusing", bundle: .module)
        case .paused: String(localized: "Paused", bundle: .module)
        case .overrun: String(localized: "Overtime", bundle: .module)
        case .breakTime: String(localized: "Break", bundle: .module)
        case .breakOver: String(localized: "Break over", bundle: .module)
        }
    }

    @ViewBuilder
    private func timerActions(_ phase: PomodoroPhase) -> some View {
        if phase == .overrun {
            let duration = FocusText.minutes(engine.settings.breakMinutes)
            let breakLabel = String(localized: "Log and Start a \(duration) Break", bundle: .module)
            iconButton("cup.and.saucer", label: breakLabel) { engine.logAndStartBreak() }
            iconButton("checkmark", label: String(localized: "Log & Complete Task", bundle: .module)) {
                engine.logAndCompleteTask()
            }
            iconButton("play.fill", label: String(localized: "Log & Continue Focus", bundle: .module)) {
                engine.logAndContinueFocus()
            }
        } else if phase == .breakTime || phase == .breakOver {
            iconButton("play.fill", label: String(localized: "Start Next Focus", bundle: .module), action: engine.startFocus)
            if phase == .breakTime {
                iconButton("forward.end.fill", label: String(localized: "Skip Break", bundle: .module), action: engine.skipBreak)
            }
        } else {
            if phase == .paused {
                iconButton("play.fill", label: String(localized: "Resume", bundle: .module), action: engine.resumeFocus)
            } else {
                iconButton("pause.fill", label: String(localized: "Pause", bundle: .module), action: engine.pauseFocus)
            }
            iconButton("checkmark", label: String(localized: "Complete Session", bundle: .module)) {
                engine.finishSession(outcome: .completed)
            }
            iconButton("xmark", label: String(localized: "Log as Interrupted", bundle: .module)) {
                engine.finishSession(outcome: .interrupted)
            }
        }
    }

    private func remainingSection(_ remaining: [MenuBarDueTask], calendar: Calendar) -> some View {
        let entries = visibleEntries(remaining)
        return VStack(spacing: 4) {
            HStack {
                caption(String(localized: "Remaining today", bundle: .module))
                Spacer()
                Text(remaining.count.formatted(.number.locale(locale)))
                    .monospacedDigit()
                    .accessibilityLabel(Text("\(remaining.count) due tasks", bundle: .module))
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(supportingText)
            .padding(.horizontal, 12)
            .padding(.top, 7)

            if !entries.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.task.id) { index, entry in
                            taskRow(entry, position: index, calendar: calendar, entries: entries)
                        }
                    }
                    .padding(.horizontal, 5)
                }
                .frame(height: min(CGFloat(entries.count) * taskRowHeight, 200))
                .defaultScrollAnchor(.top)
            }
        }
        .padding(.bottom, 6)
        .focusSection()
    }

    private func visibleEntries(_ remaining: [MenuBarDueTask]) -> [MenuBarDueTask] {
        var entries = remaining
        for row in completing.sorted(by: { $0.position < $1.position }) where !entries.contains(where: {
            $0.task.id == row.entry.task.id
        }) {
            entries.insert(row.entry, at: min(row.position, entries.count))
        }
        return entries
    }

    private func taskRow(
        _ entry: MenuBarDueTask, position: Int, calendar: Calendar, entries: [MenuBarDueTask]
    ) -> some View {
        let task = entry.task
        let isCompleting = completing.contains { $0.entry.task.id == task.id }
        let isHighlighted = hoveredTask == task.id || focusedButton?.taskID == task.id

        return HStack(spacing: 5) {
            Button {
                complete(entry, position: position)
            } label: {
                TaskCompletionCircle(completed: isCompleting)
            }
            .buttonStyle(.plain)
            .disabled(isCompleting)
            .focusable(!isCompleting, interactions: .edit)
            .focused($focusedButton, equals: .complete(task.id))
            .help(completionLabel(task))
            .accessibilityLabel(completionLabel(task))
            .accessibilityIdentifier("menu-task-complete-\(task.id)")

            Text(task.title)
                .font(.subheadline)
                .lineLimit(1)
                .strikethrough(isCompleting)
                .foregroundStyle(isCompleting ? .secondary : .primary)
            Spacer(minLength: 2)
            if isHighlighted && !isCompleting {
                let label = startLabel(task)
                RowPlayButton(label: Text(verbatim: label)) { startTimer(for: task.id) }
                    .help(label)
                    .focusable(interactions: .edit)
                    .focused($focusedButton, equals: .start(task.id))
                    .accessibilityIdentifier("menu-task-start-\(task.id)")
            } else {
                HStack(spacing: 4) {
                    Text(dueLabel(entry, calendar: calendar))
                        .monospacedDigit()
                        .lineLimit(1)
                        .foregroundStyle(entry.isOverdue ? YishiPalette.overdue : supportingText)
                    if let recurrence = task.recurrence {
                        Image(systemName: "repeat")
                            .foregroundStyle(supportingText)
                            .accessibilityLabel(TaskRepeatFormatting.label(for: recurrence, calendar: calendar, locale: locale))
                    }
                }
                .font(.caption)
            }
        }
        .padding(.horizontal, 5)
        .frame(height: taskRowHeight)
        .background(isHighlighted ? Color.primary.opacity(0.055) : .clear, in: .rect(cornerRadius: 5))
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(startLabel(task))) {
            if !isCompleting { startTimer(for: task.id) }
        }
        .accessibilityIdentifier("menu-task-row-\(task.id)")
        .onHover { hovering in
            if hovering { hoveredTask = task.id } else if hoveredTask == task.id { hoveredTask = nil }
        }
        .onMoveCommand { direction in moveFocus(direction, from: task.id, rows: entries) }
    }

    private func caption(_ label: String) -> some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(supportingText)
            .accessibilityAddTraits(.isHeader)
    }

    private func iconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 23, height: 23)
                .contentShape(Rectangle())
        }
        .buttonBorderShape(.circle)
        .controlSize(.small)
        .help(label)
        .accessibilityLabel(label)
        .focusable(interactions: .edit)
    }

    private func completionLabel(_ task: TaskItem) -> String {
        String(localized: "Mark \(task.title) complete", bundle: .module)
    }

    private func startLabel(_ task: TaskItem) -> String {
        String(localized: "Start timer for \(task.title)", bundle: .module)
    }

    private func dueLabel(_ entry: MenuBarDueTask, calendar: Calendar) -> String {
        let date = entry.dueDate
        let time = PlanningFormatting.taskTimeLabel(date, calendar: calendar, locale: locale)
        if entry.isOverdue {
            let day = PlanningFormatting.taskDayLabel(date, relativeTo: engine.currentDate, calendar: calendar, locale: locale)
            return entry.task.isDueAllDay ? String(localized: "Overdue · \(day)", bundle: .module)
                : String(localized: "Overdue · \(day) \(time)", bundle: .module)
        }
        return entry.task.isDueAllDay ? String(localized: "All day", bundle: .module) : time
    }

    private func complete(_ entry: MenuBarDueTask, position: Int?) {
        guard engine.completeTask(entry.task.id) != nil else { return }
        if let notice = engine.pendingUndoCompletion, notice.taskID == entry.task.id {
            engine.dismissPendingUndoCompletion(id: notice.id)
        }
        guard let position else { return }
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
        case .right: focusedButton = .start(id)
        case .up, .down:
            let candidates = direction == .up ? rows[..<position].reversed().map(\.task.id)
                : rows.dropFirst(position + 1).map(\.task.id)
            if let target = candidates.first(where: { candidate in !completing.contains { $0.entry.task.id == candidate } }) {
                focusedButton = .complete(target)
            }
        default: break
        }
    }

    private var footer: some View {
        HStack {
            Button(action: showTasks) {
                HStack(spacing: 5) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 15, height: 15)
                        .accessibilityHidden(true)
                    Text("Open Next", bundle: .module)
                    Text(verbatim: "⌘O")
                        .font(.caption)
                        .foregroundStyle(supportingText)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 4)
            }
            .keyboardShortcut("o")
            Spacer()
            iconButton("power", label: String(localized: "Quit Next ⌘Q", bundle: .module)) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .focusSection()
    }

    private func showTasks() {
        navigation.requestedTasks = true
        dismiss()
        openWindow(id: YishiMacWindowNavigation.windowID)
        NSApplication.shared.activate()
    }
}
#endif
