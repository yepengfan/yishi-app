import SwiftUI
import YishiCore

enum TaskStepText {
    static func progress(done: Int, total: Int) -> String {
        String(localized: "\(done) of \(total) done", bundle: .module)
    }

    static func next(_ step: TaskStep, in owner: some StepContainer) -> String {
        let progress = owner.stepProgress
        return String(
            localized: "Next step: \(step.title), \(Self.progress(done: progress.done, total: progress.total))",
            bundle: .module
        )
    }

    /// What VoiceOver adds to a task row: its priority, its next step and the effort of a started task.
    static func rowProgress(for owner: some StepContainer, priority: String, effort: Text?) -> Text {
        var value = Text(verbatim: priority)
        if let step = owner.nextStep { value = Text("\(value) · \(Text(verbatim: next(step, in: owner)))", bundle: .module) }
        if let effort { value = Text("\(value) · \(effort)", bundle: .module) }
        return value
    }

    /// The undo toast message after checking a step, naming any step checked along with it.
    static func checked(_ title: String, autoChecked ancestor: String?, withDescendants: Bool) -> String {
        if let ancestor {
            return String(localized: "Checked “\(title)”; “\(ancestor)” is done too", bundle: .module)
        }
        if withDescendants {
            return String(localized: "Checked “\(title)” and its steps", bundle: .module)
        }
        return String(localized: "Checked “\(title)”", bundle: .module)
    }
}

/// The "Next" line on task, queue item, and suggested queue item rows: the deepest first unchecked
/// step with progress counted on the top-level steps.
struct TaskNextStepLine<Owner: StepContainer>: View {
    let owner: Owner
    /// Task rows speak the step in their accessibility value; queue rows read this line itself.
    private let speaksStep: Bool

    init(task: Owner) {
        owner = task
        speaksStep = false
    }

    init(item: Owner) {
        owner = item
        speaksStep = true
    }

    var body: some View {
        let progress = owner.stepProgress
        if let step = owner.nextStep {
            HStack(spacing: 5) {
                ZStack {
                    Circle().strokeBorder(.secondary.opacity(0.35), lineWidth: 1.5)
                    Circle()
                        .trim(from: 0, to: Double(progress.done) / Double(max(1, progress.total)))
                        .stroke(YishiPalette.focus, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(0.75)
                }
                .frame(width: 12, height: 12)

                Text("Next: \(step.title)", bundle: .module)
                    .lineLimit(1)
                Text("· \(progress.done)/\(progress.total)", bundle: .module)
                    .monospacedDigit()
                    .fixedSize()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: TaskStepText.next(step, in: owner)))
            .accessibilityHidden(!speaksStep)
        }
    }
}

extension StepContainer {
    /// The timer keeps room for the ancestor path so the dial stays put while moving between levels.
    var hasNestedSteps: Bool { steps.contains { $0.parentID != nil } }
}

/// The timer page's current step: its ancestor path in small gray text above a tappable step line.
struct TaskTimerStepButton<Owner: StepContainer>: View {
    let owner: Owner
    let step: TaskStep
    let action: () -> Void

    init(task: Owner, step: TaskStep, action: @escaping () -> Void) {
        owner = task
        self.step = step
        self.action = action
    }

    var body: some View {
        let progress = owner.stepProgress
        let path = owner.nextStepPath
        Button(action: action) {
            VStack(spacing: 2) {
                if !path.isEmpty {
                    Text(path.joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityIdentifier("focus-current-step-path")
                }
                HStack(spacing: 6) {
                    Image(systemName: "circle")
                        .foregroundStyle(.secondary)
                    Text(step.title)
                        .lineLimit(1)
                    Text("· \(min(progress.total, progress.done + 1))/\(progress.total)", bundle: .module)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .font(.subheadline)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: owner.hasNestedSteps ? 44 : 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(path.isEmpty
            ? TaskStepText.next(step, in: owner)
            : "\(path.joined(separator: ", ")), \(TaskStepText.next(step, in: owner))")
        .accessibilityIdentifier("focus-current-step")
    }
}

/// The name of the timed item, in full up to three lines. The circle beside it stays at the first line.
struct TimerPageTitle: View {
    let title: String
    /// What the second and third lines add to the height of the page.
    @Binding var wrappedHeight: CGFloat
    @State private var height: CGFloat = 0
    @State private var lineHeight: CGFloat = 0

    var body: some View {
        Text(title)
            .foregroundStyle(.primary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(VerticalAlignment.center) { text in
                (text.height - (text[.lastTextBaseline] - text[.firstTextBaseline])) / 2
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
            .background {
                Text(verbatim: "0")
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { lineHeight = $0 })
                    .hidden()
            }
            .font(.title3.weight(.medium))
            .onChange(of: lineHeight > 0 ? max(0, height - lineHeight) : 0, initial: true) { _, added in
                wrappedHeight = added
            }
    }
}

/// Sizes the timer page's dial so a short window still shows every control.
struct TimerPageLayout {
    let diameter: CGFloat
    let topSpace: CGFloat
    let bottomSpace: CGFloat
    /// Checking a step shows its undo message at the bottom, so a page with a step keeps its buttons above it.
    let undoSpace: CGFloat
    /// Only a title of several lines on a short page needs this. The dial and the buttons keep their size.
    let scrolls: Bool

    init(space: CGSize, target: FocusTarget?, maxDiameter: CGFloat, wrappedTitleHeight: CGFloat = 0) {
        // The step line's height, plus the ancestor path when nested and a queue item's extra readout line.
        let stepSpace: CGFloat = switch target {
        case .task(let task) where task.nextStep != nil: task.hasNestedSteps ? 61 : 45
        case .queueItem(_, let item) where item.nextStep != nil: item.hasNestedSteps ? 73 : 57
        default: 0
        }
        let showsStep = stepSpace > 0
        topSpace = showsStep ? 4 : 0
        undoSpace = showsStep ? 52 : 0
        let reserved = 138 + stepSpace + undoSpace + topSpace
        diameter = max(1, min(maxDiameter, space.width - 32, space.height - reserved))
        // The lines take the free space first, and then the margin below the buttons.
        let missing = wrappedTitleHeight - max(0, space.height - reserved - diameter)
        let margin = min(30, space.height * 0.06)
        bottomSpace = missing > 0 ? max(4, margin - missing) : margin
        scrolls = missing > margin - 4
    }
}

/// Steps detached from their task or queue item, for readouts that only need the tree.
struct StepList: StepContainer, Equatable {
    let steps: [TaskStep]
}

/// The owner to complete once its last top-level step was checked outside its editor.
struct StepCompletionRequest: Equatable {
    let target: TimerTarget
    let title: String
    let completeLabel: String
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
                    message: TaskStepText.checked(
                        notice.title, autoChecked: notice.autoCheckedTitle, withDescendants: notice.checkedDescendants
                    ),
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
        completeLabel: String = String(localized: "Complete Task", bundle: .module),
        isPresented: Binding<Bool>,
        complete: @escaping () -> Void
    ) -> some View {
        alert(String(localized: "All steps done", bundle: .module), isPresented: isPresented) {
            Button(String(localized: "Not Now", bundle: .module), role: .cancel) {}
            Button(completeLabel, action: complete)
                .keyboardShortcut(.defaultAction)
        } message: {
            Text("Mark \"\(title)\" as complete too?", bundle: .module)
        }
    }
}
