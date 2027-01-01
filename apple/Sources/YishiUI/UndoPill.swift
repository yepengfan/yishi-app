import SwiftUI
import YishiCore

/// The last completion, restore, move, correction or deletion on a page that can still be undone.
struct UndoableAction {
    enum Page { case tasks, queues, schedule }

    let id: UUID
    let message: String
    let accessibilityLabel: String
    let identifier: String
    /// The name in the Mac's Edit menu, after "Undo".
    let menuName: String
    let expiresAt: Date
    /// Undo of a restore completes the task again, so it is felt like any other completion.
    private var completesTask = false
    private let undo: () -> Void

    @MainActor
    func press(_ engine: PomodoroEngine, feedback: TouchFeedback?) {
        if completesTask { feedback.press(engine, undo) } else { undo() }
    }

    @MainActor
    init?(on page: Page, engine: PomodoroEngine, at now: Date, calendar: Calendar, locale: Locale) {
        let action = switch page {
        case .tasks:
            engine.activeUndoCompletion(at: now).map { notice in
                Self(
                    id: notice.id,
                    message: PlanningFormatting.completedMessage(notice, now: now, calendar: calendar, locale: locale),
                    accessibilityLabel: String(localized: "Undo completion of \(notice.taskTitle)", bundle: .module),
                    identifier: "task-completion-undo", menuName: String(localized: "Complete Task", bundle: .module),
                    expiresAt: notice.completedAt.addingTimeInterval(CompletedTaskUndoNotice.defaultDisplayDuration),
                    undo: { engine.undoTaskCompletion() }
                )
            } ?? engine.activeRestoreUndo(at: now).map { notice in
                Self(
                    id: notice.id, message: String(localized: "Restored “\(notice.taskTitle)”", bundle: .module),
                    accessibilityLabel: String(localized: "Undo restoring \(notice.taskTitle)", bundle: .module),
                    identifier: "task-restore-undo", menuName: String(localized: "Restore Task", bundle: .module),
                    expiresAt: notice.expiresAt, completesTask: true, undo: engine.undoTaskRestore
                )
            } ?? engine.activeMoveUndo(at: now).map { notice in
                Self(
                    id: notice.id,
                    message: notice.day == .today
                        ? String(localized: "Moved “\(notice.taskTitle)” to today", bundle: .module)
                        : String(localized: "Moved “\(notice.taskTitle)” to tomorrow", bundle: .module),
                    accessibilityLabel: String(localized: "Undo moving \(notice.taskTitle)", bundle: .module),
                    identifier: "task-move-undo", menuName: notice.day.actionTitle,
                    expiresAt: notice.expiresAt, undo: engine.undoTaskMove
                )
            }
        case .queues:
            engine.activeQueueItemUndo(at: now).map { notice in
                Self(
                    id: notice.id, message: String(localized: "Completed “\(notice.itemTitle)”", bundle: .module),
                    accessibilityLabel: String(localized: "Undo completion of \(notice.itemTitle)", bundle: .module),
                    identifier: "queue-item-undo", menuName: String(localized: "Complete Item", bundle: .module),
                    expiresAt: notice.completedAt.addingTimeInterval(CompletedQueueItemUndoNotice.defaultDisplayDuration),
                    undo: { engine.undoPendingQueueItemCompletion() }
                )
            }
        case .schedule:
            engine.pendingSessionChange.flatMap { notice -> Self? in
                guard now < notice.expiresAt else { return nil }
                return Self(
                    id: notice.id,
                    message: String(
                        localized: "Changed to \(ScheduleFormatting.duration(notice.session.actualSeconds))", bundle: .module
                    ),
                    accessibilityLabel: String(
                        localized: "Undo changing the session of \(notice.session.taskTitle)", bundle: .module
                    ),
                    identifier: "session-change-undo", menuName: String(localized: "Change Session", bundle: .module),
                    expiresAt: notice.expiresAt, undo: engine.undoSessionChange
                )
            }
        }
        if let action = action ?? Self(deletionOn: page, engine: engine, at: now) { self = action } else { return nil }
    }

    @MainActor
    private init?(deletionOn page: Page, engine: PomodoroEngine, at now: Date) {
        guard let notice = engine.pendingDeletion, now < notice.expiresAt else { return nil }
        var message = String(localized: "Deleted “\(notice.title)”", bundle: .module)
        var accessibilityLabel = String(localized: "Undo deletion of \(notice.title)", bundle: .module)
        switch (notice.target, page) {
        case (.item(.task), .tasks):
            identifier = "task-deletion-undo"
            menuName = String(localized: "Delete Task", bundle: .module)
        case (.item(.queueItem), .queues):
            identifier = "queue-item-deletion-undo"
            menuName = String(localized: "Delete Item", bundle: .module)
        case (.session, .schedule):
            message = String(localized: "Session deleted", bundle: .module)
            accessibilityLabel = String(localized: "Undo deleting the session of \(notice.title)", bundle: .module)
            identifier = "session-deletion-undo"
            menuName = String(localized: "Delete Session", bundle: .module)
        default: return nil
        }
        id = notice.id
        self.message = message
        self.accessibilityLabel = accessibilityLabel
        expiresAt = notice.expiresAt
        undo = engine.undoDeletion
    }

    private init(
        id: UUID, message: String, accessibilityLabel: String, identifier: String, menuName: String,
        expiresAt: Date, completesTask: Bool = false, undo: @escaping () -> Void
    ) {
        self.id = id
        self.message = message
        self.accessibilityLabel = accessibilityLabel
        self.identifier = identifier
        self.menuName = menuName
        self.expiresAt = expiresAt
        self.completesTask = completesTask
        self.undo = undo
    }
}

#if os(macOS)
private final class UndoTarget {}
#endif

/// Shows the undo pill of a page for 3.5 seconds. On the Mac, Edit > Undo does the same while it shows.
struct UndoPill: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(TouchFeedback.self) private var touchFeedback: TouchFeedback?
    #if os(macOS)
    @Environment(\.undoManager) private var undoManager
    /// Each pill removes only its own entry, also while one page replaces another.
    @State private var undoTarget = UndoTarget()
    #endif
    let engine: PomodoroEngine
    let page: UndoableAction.Page
    var overrideNow: Date?
    var insets = pageInsets

    private static let pageInsets = EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 16)
    #if os(iOS)
    static let taskListInsets = pageInsets
    #else
    /// The list on Tasks stands inside the padding of its page.
    static let taskListInsets = EdgeInsets(top: 0, leading: 4, bottom: 10, trailing: 4)
    #endif

    private var now: Date { overrideNow ?? engine.currentDate }

    var body: some View {
        let action = UndoableAction(on: page, engine: engine, at: now, calendar: calendar, locale: locale)
        VStack(spacing: 0) {
            if let action {
                TaskUndoToastPill(
                    message: action.message, undoLabel: action.accessibilityLabel, undoID: action.identifier,
                    onUndo: { run(action) }
                )
                .padding(insets)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: action?.id) {
            guard let action else { return }
            try? await Task.sleep(for: .seconds(max(0, action.expiresAt.timeIntervalSince(now))))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) { engine.finishUndo(id: action.id) }
        }
        #if os(macOS)
        .onChange(of: action?.id, initial: true) { _, _ in offerInEditMenu(action) }
        .onDisappear { undoManager?.removeAllActions(withTarget: undoTarget) }
        #endif
    }

    private func run(_ action: UndoableAction) {
        withAnimation(.easeInOut(duration: 0.2)) { action.press(engine, feedback: touchFeedback) }
    }

    #if os(macOS)
    /// The window's own undo manager also holds typing, so inside a text field Command-Z undoes the typing first.
    private func offerInEditMenu(_ action: UndoableAction?) {
        undoManager?.removeAllActions(withTarget: undoTarget)
        guard let action else { return }
        undoManager?.registerUndo(withTarget: undoTarget) { _ in
            MainActor.assumeIsolated { run(action) }
        }
        undoManager?.setActionName(action.menuName)
    }
    #endif
}
