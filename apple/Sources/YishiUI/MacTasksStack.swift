#if os(macOS)
import SwiftUI
import YishiCore

/// Tasks and its Completed page on a Mac, each with the editor of a task beside it.
///
/// A Mac shows an inspector only beside the page of a `NavigationStack` that carries it. Only the page in front
/// presents its own, so the one behind keeps its width and its place.
struct MacTasksStack<Tasks: View, Completed: View, Editor: View>: View {
    @Environment(\.taskInspectorMaxWidth) private var inspectorMaxWidth
    @Binding var showsCompleted: Bool
    let task: TaskItem?
    @Binding var showsEditor: Bool
    let tasks: Tasks
    let completed: Completed
    @ViewBuilder let editor: (TaskItem) -> Editor

    var body: some View {
        NavigationStack {
            tasks
                .environment(\.isCoveredByPage, showsCompleted)
                .inspector(isPresented: presentsEditor(onCompleted: false)) { inspector }
                .navigationDestination(isPresented: $showsCompleted) {
                    completed
                        .inspector(isPresented: presentsEditor(onCompleted: true)) { inspector }
                        // The system's button removes the page and its editor before the app can ask about changes.
                        .navigationBarBackButtonHidden()
                        .toolbar { MacBackButton(to: .tasks, identifier: "completed-back") { showsCompleted = false } }
                }
        }
    }

    private func presentsEditor(onCompleted: Bool) -> Binding<Bool> {
        Binding { showsCompleted == onCompleted && showsEditor } set: { isPresented in
            if showsCompleted == onCompleted { showsEditor = isPresented }
        }
    }

    @ViewBuilder private var inspector: some View {
        if let task {
            editor(task)
                // A new date from the row opens the editor again. It holds a copy of the task.
                .id([AnyHashable(task.id), AnyHashable(task.deadline)])
                .inspectorColumnWidth(
                    min: MacWindowLayout.inspectorMinimumWidth,
                    ideal: MacWindowLayout.inspectorMinimumWidth,
                    max: inspectorMaxWidth
                )
        }
    }
}
#endif
