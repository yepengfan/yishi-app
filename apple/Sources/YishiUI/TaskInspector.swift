#if os(macOS)
import SwiftUI
import YishiCore

extension View {
    /// Shows the editor of a task beside this page. A Mac shows an inspector only beside the page of a
    /// `NavigationStack` that carries it, so every page of the stack that opens a task has its own.
    func taskInspector(
        for task: TaskItem?, isPresented: Binding<Bool>, @ViewBuilder editor: @escaping (TaskItem) -> some View
    ) -> some View {
        modifier(TaskInspector(task: task, isPresented: isPresented, editor: editor))
    }
}

private struct TaskInspector<Editor: View>: ViewModifier {
    @Environment(\.taskInspectorMaxWidth) private var maxWidth
    let task: TaskItem?
    @Binding var isPresented: Bool
    @ViewBuilder let editor: (TaskItem) -> Editor

    func body(content: Content) -> some View {
        content.inspector(isPresented: $isPresented) {
            if let task {
                editor(task)
                    .id(task.id)
                    .inspectorColumnWidth(
                        min: MacWindowLayout.inspectorMinimumWidth,
                        ideal: MacWindowLayout.inspectorMinimumWidth,
                        max: maxWidth
                    )
            }
        }
    }
}
#endif
