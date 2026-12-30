#if os(macOS)
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct MacTasksStackTests {
    @Test("The detail of a task shows beside the Completed page")
    func inspectorBesideCompletedPage() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Read the report"))
        engine.completeTask(task.id)
        let state = TasksPageState()
        let window = window(engine: engine, state: state)
        defer { window.close() }

        try await settle(window)
        state.showsCompleted = true
        try await settle(window)
        #expect(titleField(in: window) == nil)
        state.editingTask = engine.tasks.first { $0.id == task.id }
        try await settle(window)
        let field = try #require(titleField(in: window))
        #expect(field.visibleRect.width > 100)
        #expect(state.showsCompleted)
    }

    @Test("Tasks keeps its place at the bottom of the list, where a covered page would move it by the toolbar")
    func placeInTasks() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        for index in 0..<30 { engine.addTask(title: "Task \(index)", deadline: now.addingTimeInterval(3600)) }
        let state = TasksPageState()
        let window = window(engine: engine, state: state)
        defer { window.close() }
        try await settle(window)
        let list = try #require(window.contentView.flatMap(longList))
        let bottom = try #require(list.documentView).frame.height - list.contentView.bounds.height
        for place in [bottom, 300] {
            list.contentView.scroll(to: CGPoint(x: 0, y: place))
            list.reflectScrolledClipView(list.contentView)
            try await settle(window)
            let before = list.contentView.bounds.minY
            #expect(before > 100)
            state.showsCompleted = true
            try await settle(window)
            state.showsCompleted = false
            try await settle(window)
            #expect(abs(list.contentView.bounds.minY - before) < 1)
        }
    }

    @Test("A reminder that opens Tasks from another page leaves its tasks highlighted")
    func reminderOpensTasks() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let tasks = (0..<2).compactMap { engine.addTask(title: "Task \($0)", deadline: now) }
        let state = TasksPageState()
        state.showsTasks = false
        let window = window(engine: engine, state: state)
        defer { window.close() }
        try await settle(window)

        state.reminders.pendingReveal = TaskReminderReveal(taskIDs: tasks.map(\.id))
        state.showsTasks = true
        try await settle(window)
        #expect(state.reminders.pendingReveal == nil)
        #expect(state.reminders.highlightedTaskIDs == Set(tasks.map(\.id)))

        state.showsTasks = false
        try await settle(window)
        #expect(state.reminders.highlightedTaskIDs.isEmpty)
    }

    @Test("A reminder that opens while the Completed page is in front leaves its tasks highlighted in Tasks")
    func reminderOverCompletedPage() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let ids = (0..<3).compactMap { engine.addTask(title: "Task \($0)", deadline: now)?.id }
        engine.completeTask(ids[0])
        let open = Set(ids.dropFirst())
        let state = TasksPageState()
        let window = window(engine: engine, state: state)
        defer { window.close() }
        try await settle(window)
        state.showsCompleted = true
        try await settle(window)

        // The app does both at once for a reminder. The end of the animation must not clear the highlight.
        state.showsCompleted = false
        state.reminders.pendingReveal = TaskReminderReveal(taskIDs: Array(open))
        for _ in 0..<3 { try await settle(window) }
        #expect(!state.showsCompleted)
        #expect(state.reminders.highlightedTaskIDs == open)
    }

    private func longList(in view: NSView) -> NSScrollView? {
        if let list = view as? NSScrollView, (list.documentView?.frame.height ?? 0) > 900 { return list }
        return view.subviews.lazy.compactMap(longList).first
    }

    private func window(engine: PomodoroEngine, state: TasksPageState) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1200, height: 700),
            styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: TasksPage(engine: engine, state: state))
        host.sceneBridgingOptions = [.toolbars, .title]
        window.contentView = host
        return window
    }

    private func settle(_ window: NSWindow) async throws {
        for _ in 0..<24 {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
        }
    }

    private func titleField(in window: NSWindow) -> NSView? {
        window.contentView.flatMap(titleField)
    }

    private func titleField(_ view: NSView) -> NSView? {
        let text = (view as? NSTextField).flatMap { $0.isEditable ? $0.stringValue : nil } ?? (view as? NSTextView)?.string
        if text == "Read the report", !view.isHiddenOrHasHiddenAncestor { return view }
        return view.subviews.lazy.compactMap(titleField).first
    }
}

@MainActor @Observable
private final class TasksPageState {
    var showsCompleted = false
    var editingTask: TaskItem?
    var showsTasks = true
    var reminders = PlanningReminderPresentation()
}

private struct TasksPage: View {
    let engine: PomodoroEngine
    @Bindable var state: TasksPageState

    var body: some View {
        MacSidebarNavigation(
            engine: engine, destination: .constant(.planning), isTimerPresented: false,
            isTaskInspectorPresented: state.editingTask != nil, onChooseAgain: { _ in },
            page: {
                if state.showsTasks {
                    PlanningScreenView(
                        engine: engine, editingTask: $state.editingTask, showsCompleted: $state.showsCompleted,
                        onLaunchFocus: { _ in }
                    )
                }
            }
        )
        .environment(\.planningReminderPresentation, $state.reminders)
        .environment(\.restoresMacSidebarScene, false)
    }
}
#endif
