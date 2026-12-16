import SwiftUI
import YishiCore

enum TaskStepText {
    static func progress(done: Int, total: Int) -> String {
        String(localized: "\(done) of \(total) done", bundle: .module)
    }

    static func next(_ step: TaskStep, in task: TaskItem) -> String {
        String(localized: "Next step: \(step.title), \(progress(done: task.doneStepCount, total: task.steps.count))", bundle: .module)
    }

    static func rowProgress(for task: TaskItem, effort: Text) -> Text {
        guard let step = task.nextStep else { return effort }
        return Text("\(Text(verbatim: next(step, in: task))) · \(effort)", bundle: .module)
    }
}

struct TaskNextStepLine: View {
    let task: TaskItem

    var body: some View {
        if let step = task.nextStep {
            HStack(spacing: 5) {
                ZStack {
                    Circle().strokeBorder(.secondary.opacity(0.35), lineWidth: 1.5)
                    Circle()
                        .trim(from: 0, to: Double(task.doneStepCount) / Double(task.steps.count))
                        .stroke(YishiPalette.focus, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(0.75)
                }
                .frame(width: 12, height: 12)

                Text("Next: \(step.title)", bundle: .module)
                    .lineLimit(1)
                Text("· \(task.doneStepCount)/\(task.steps.count)", bundle: .module)
                    .monospacedDigit()
                    .fixedSize()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }
}

struct TaskTimerStepButton: View {
    let task: TaskItem
    let step: TaskStep
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
                Text(step.title)
                    .lineLimit(1)
                Text("· \(task.doneStepCount + 1)/\(task.steps.count)", bundle: .module)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .font(.subheadline)
            .padding(.horizontal, 8)
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TaskStepText.next(step, in: task))
        .accessibilityIdentifier("focus-current-step")
    }
}

struct TaskStepUndoOverlay: ViewModifier {
    let engine: PomodoroEngine
    var showsInline = false

    func body(content: Content) -> some View {
        Group {
            if showsInline {
                VStack(alignment: .leading, spacing: 4) {
                    content
                    toast
                }
            } else {
                content.overlay(alignment: .bottom) {
                    toast
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
            }
        }
        .task(id: engine.pendingStepUndo?.id) {
            guard let notice = engine.pendingStepUndo else { return }
            let elapsed = engine.currentDate.timeIntervalSince(notice.checkedAt)
            let remaining = max(0, CompletedTaskUndoNotice.defaultDisplayDuration - elapsed)
            do {
                try await Task.sleep(for: .seconds(remaining))
                withAnimation { engine.dismissTaskStepUndo(id: notice.id) }
            } catch {
                return
            }
        }
    }

    private var toast: some View {
        Group {
            if let notice = engine.pendingStepUndo {
                TaskUndoToastPill(
                    message: String(localized: "Checked “\(notice.title)”", bundle: .module),
                    undoLabel: String(localized: "Undo checking \(notice.title)", bundle: .module),
                    undoID: "task-step-undo",
                    onUndo: engine.undoTaskStepCheck
                )
            }
        }
    }
}

extension View {
    func confirmTaskStepCompletion(
        _ title: String,
        isPresented: Binding<Bool>,
        complete: @escaping () -> Void
    ) -> some View {
        alert(String(localized: "All steps done", bundle: .module), isPresented: isPresented) {
            Button(String(localized: "Not Now", bundle: .module), role: .cancel) {}
            Button(String(localized: "Complete Task", bundle: .module), action: complete)
                .keyboardShortcut(.defaultAction)
        } message: {
            Text("Mark \"\(title)\" as complete too?", bundle: .module)
        }
    }
}
