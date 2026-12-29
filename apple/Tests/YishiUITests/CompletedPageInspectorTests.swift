#if os(macOS)
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct CompletedPageInspectorTests {
    @Test("The detail of a task shows beside the Completed page")
    func inspectorBesideCompletedPage() async throws {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Read the report"))
        engine.completeTask(task.id)
        let state = TasksPageState()
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1200, height: 700),
            styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: TasksPage(engine: engine, state: state))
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
}

private struct TasksPage: View {
    let engine: PomodoroEngine
    @Bindable var state: TasksPageState

    var body: some View {
        MacSidebarNavigation(
            engine: engine, destination: .constant(.planning), isTimerPresented: false,
            isTaskInspectorPresented: state.editingTask != nil, onChooseAgain: { _ in },
            page: {
                PlanningScreenView(
                    engine: engine, editingTask: $state.editingTask, showsCompleted: $state.showsCompleted,
                    onLaunchFocus: { _ in }
                )
            }
        )
        .environment(\.restoresMacSidebarScene, false)
    }
}
#endif
