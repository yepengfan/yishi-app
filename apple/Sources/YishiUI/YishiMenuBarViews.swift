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
                .storageGate(engine: engine)
        } label: {
            MenuBarReminderWindow(engine: engine, reminders: reminders) {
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
    let engine: PomodoroEngine
    let reminders: TaskReminderCoordinator?
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .onChange(of: reminders?.requestToReveal, initial: true) { _, reveal in
                if reveal != nil { showMainWindow() }
            }
            .onChange(of: engine.requestedCompletion, initial: true) { _, target in
                if target != nil { showMainWindow() }
            }
    }

    private func showMainWindow() {
        openWindow(id: YishiMacWindowNavigation.windowID)
        NSApplication.shared.activate()
    }
}

@MainActor
@Observable
final class MenuBarTimerReadout {
    struct Status: Equatable {
        let phase: PomodoroPhase
        let text: String?
    }

    var status: Status?
    var updatedAt: Date?

    func text(for engine: PomodoroEngine) -> String? {
        status?.phase == engine.phase ? status?.text : engine.menuBarCompactTimeText()
    }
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

    static func statusSymbol(for phase: PomodoroPhase) -> String {
        phase.isMenuBarBreak ? "cup.and.saucer" : "timer"
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: Self.statusSymbol(for: engine.phase))
                .symbolRenderingMode(.monochrome)
                .accessibilityLabel(statusLabel)
            if let text = readout.text(for: engine) {
                Text(text)
                    .monospacedDigit()
            }
        }
        // A TimelineView inside the MenuBarExtra label can trigger a status-item redraw loop.
        .task(id: RefreshKey(phase: engine.phase, sessionID: engine.activeSession?.sessionID)) {
            while !Task.isCancelled {
                let now = engine.currentDate
                engine.tick(at: now)
                readout.status = .init(phase: engine.phase, text: engine.menuBarCompactTimeText(at: now))
                readout.updatedAt = now
                guard engine.phase != .ready else { return }
                let delay = if engine.phase == .breakOver, let closing = engine.nextTransitionDate {
                    engine.delay(until: closing)
                } else {
                    MenuBarTimerRefresh.delayToNextSecond(after: engine.currentDate)
                }
                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return
                }
            }
        }
    }

    private var statusLabel: Text {
        switch engine.phase {
        case .breakTime: Text("Break", bundle: .module)
        case .breakOver: Text("Break over", bundle: .module)
        default: Text("Focus Timer", bundle: .module)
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
    @State private var questions = TimerQuestions()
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
                    switch MenuBarCardState(engine: engine, next: selection.next) {
                    case .empty:
                        nextCard(nil, calendar: calendar)
                    case .next(let entry):
                        nextCard(entry, calendar: calendar)
                    case .timer(let phase, let target):
                        YishiMenuBarTimerCard(
                            engine: engine, phase: phase, target: target, readout: readout, questions: questions
                        )
                    }
                    if !selection.remaining.isEmpty || !completing.isEmpty {
                        Divider().padding(.horizontal, 12)
                        remainingSection(selection.remaining, todayCount: selection.todayCount, calendar: calendar)
                    }
                }
            }
            Divider()
            footer
        }
        .frame(width: 320)
        .asksTimerQuestions(questions, engine: engine)
        // The panel would open again later with the old question and its old numbers.
        .onDisappear(perform: questions.cancel)
    }

    private func nextCard(_ entry: MenuBarDueTask?, calendar: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            caption(String(localized: "Next task", bundle: .module))
            if let entry {
                nextTask(entry, calendar: calendar)
            } else {
                Text("No tasks due today", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("menu-no-tasks")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .focusSection()
    }

    private func nextTask(_ entry: MenuBarDueTask, calendar: Calendar) -> some View {
        let task = entry.task
        return HStack(alignment: .top, spacing: 7) {
            Button {
                complete(entry, position: nil)
            } label: {
                TaskCompletionCircle(completed: false)
            }
            .buttonStyle(.plain)
            .focusable(interactions: .edit)
            .accessibilityLabel(completionLabel(task))
            .accessibilityIdentifier("menu-next-complete")

            VStack(alignment: .leading, spacing: 5) {
                Text(task.title)
                    .font(.headline)
                    .lineLimit(2)
                    .frame(minHeight: 24, alignment: .leading)
                    .accessibilityIdentifier("menu-next-title")
                HStack(spacing: 4) {
                    let minutes = max(1, Int(engine.estimate(for: task).remainingMinutes.rounded(.up)))
                    if let label = dueLabel(entry, calendar: calendar) {
                        Text(label)
                            .foregroundStyle(entry.isOverdue ? YishiPalette.overdue : supportingText)
                        Text(verbatim: "·").accessibilityHidden(true)
                    }
                    Text("Est. \(FocusText.minutes(minutes))", bundle: .module)
                }
                .font(.caption)
                .foregroundStyle(supportingText)
                .monospacedDigit()
                TaskNextStepLine(task: task)
                    .accessibilityRepresentation {
                        if let step = task.nextStep { Text(verbatim: TaskStepText.next(step, in: task)) }
                    }
                TaskEffortDots(pips: engine.effortPips(for: task), diameter: 9, spacing: 5)
                    .accessibleSummary
            }
            Spacer(minLength: 0)
            let label = startLabel(task)
            RowPlayButton(label: Text(verbatim: label), isProminent: true) { startTimer(for: task.id) }
                .help(label)
                .focusable(interactions: .edit)
                .accessibilityIdentifier("menu-next-start")
        }
    }

    private func remainingSection(_ remaining: [MenuBarDueTask], todayCount: Int, calendar: Calendar) -> some View {
        let entries = visibleEntries(remaining)
        return VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "menu-bar.today-count", defaultValue: "Today · \(todayCount)", bundle: .module))
                .font(.caption.weight(.semibold))
                .foregroundStyle(supportingText)
                .monospacedDigit()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("menu-today-heading")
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
                .frame(height: min(CGFloat(entries.count), 6) * taskRowHeight)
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
            if !task.steps.isEmpty {
                Text("\(task.stepProgress.done)/\(task.stepProgress.total)", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityLabel(TaskStepText.progress(done: task.stepProgress.done, total: task.stepProgress.total))
            }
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
                    if let label = dueLabel(entry, calendar: calendar) {
                        Text(label)
                            .monospacedDigit()
                            .lineLimit(1)
                            .foregroundStyle(entry.isOverdue ? YishiPalette.overdue : supportingText)
                    }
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

    private func dueLabel(_ entry: MenuBarDueTask, calendar: Calendar) -> String? {
        guard let date = entry.dueDate else { return nil }
        let time = PlanningFormatting.taskTimeLabel(date, calendar: calendar, locale: locale)
        if entry.isOverdue {
            let day = PlanningFormatting.taskDayLabel(date, relativeTo: engine.currentDate, calendar: calendar, locale: locale)
            return entry.task.isDueAllDay ? String(localized: "Overdue · \(day)", bundle: .module)
                : String(localized: "Overdue · \(day) \(time)", bundle: .module)
        }
        return entry.task.isDueAllDay ? String(localized: "All day", bundle: .module) : time
    }

    private func complete(_ entry: MenuBarDueTask, position: Int?) {
        questions.askForTime(engine, ending: .task(entry.task.id)) { finish(entry, position: position) }
    }

    private func finish(_ entry: MenuBarDueTask, position: Int?) {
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
        questions.askToSwitch(engine, to: .task(taskID)) {
            engine.startMenuBarTimer(for: taskID, replacingActive: true)
        }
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
            .accessibilityIdentifier("menu-open-next")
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
