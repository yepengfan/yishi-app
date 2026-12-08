import SwiftUI
import YishiCore

/// Minimal native task list for creating, toggling, and selecting tasks for focus.
public struct TasksListView: View {
    @Bindable private var engine: PomodoroEngine
    private let onSelectForFocus: (() -> Void)?

    @State private var showingNewTaskSheet: Bool = false

    public init(engine: PomodoroEngine, onSelectForFocus: (() -> Void)? = nil) {
        self.engine = engine
        self.onSelectForFocus = onSelectForFocus
    }

    public var body: some View {
        List {
            if !engine.incompleteTasks.isEmpty {
                Section("Active") {
                    ForEach(engine.incompleteTasks) { task in
                        taskRow(task)
                    }
                }
            }

            if !engine.completedTasks.isEmpty {
                Section("Completed") {
                    ForEach(engine.completedTasks) { task in
                        taskRow(task)
                    }
                }
            }

            if engine.tasks.isEmpty {
                ContentUnavailableView(
                    "No Tasks",
                    systemImage: "square.grid.2x2",
                    description: Text("Add a task to bind your next focus session.")
                )
            }
        }
        .navigationTitle("Tasks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New task")
            }
        }
        .sheet(isPresented: $showingNewTaskSheet) {
            NewTaskSheet { title, estimate in
                engine.addTask(title: title, estimatedPomodoros: estimate, select: true)
            }
        }
    }

    private func taskRow(_ task: TaskItem) -> some View {
        let isSelected = engine.selectedTaskID == task.id
        let pips = engine.effortPips(for: task)

        return HStack(spacing: 12) {
            Button {
                engine.toggleTaskCompletion(task.id)
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? Color.secondary : Color.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "Mark incomplete" : "Mark completed")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.body)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)

                HStack(spacing: 4) {
                    ForEach(pips.prefix(8)) { pip in
                        Image(systemName: pip.kind == .remaining ? "circle.dashed" : "circle.fill")
                            .font(.system(size: 7, weight: .semibold))
                            .foregroundStyle(pipColor(for: pip.kind))
                    }
                }
            }

            Spacer()

            if isSelected {
                Image(systemName: "timer")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(YishiPalette.focus)
                    .accessibilityLabel("Selected for focus")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            engine.selectTask(task.id)
            onSelectForFocus?()
        }
        .contextMenu {
            Button("Focus on Task") {
                engine.selectTask(task.id)
                onSelectForFocus?()
            }
            Button(task.isCompleted ? "Mark Incomplete" : "Mark Completed") {
                engine.toggleTaskCompletion(task.id)
            }
            if engine.activeSession?.taskID != task.id {
                Divider()
                Button("Delete", role: .destructive) {
                    engine.deleteTask(task.id)
                }
            }
        }
        #if os(iOS)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if engine.activeSession?.taskID != task.id {
                Button(role: .destructive) {
                    engine.deleteTask(task.id)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        #endif
    }

    private func pipColor(for kind: EffortPip.Kind) -> Color {
        switch kind {
        case .completed:
            return .primary
        case .active:
            return YishiPalette.focus
        case .remaining:
            return .secondary.opacity(0.6)
        }
    }
}
