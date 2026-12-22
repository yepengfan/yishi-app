#if os(macOS)
import YishiCore

enum MenuBarCardState: Equatable {
    case empty
    case next(MenuBarDueTask)
    case timer(PomodoroPhase, FocusTarget?)

    @MainActor
    init(engine: PomodoroEngine, next: MenuBarDueTask?) {
        if engine.phase == .ready {
            self = next.map(Self.next) ?? .empty
        } else {
            self = .timer(engine.phase, engine.currentFocusTarget)
        }
    }

    /// The current step of the timed task or queue item, shown the same way as on the timer page.
    var currentStep: MenuBarCurrentStep? {
        guard case let .timer(phase, target?) = self, !phase.isMenuBarBreak else { return nil }
        switch target {
        case .task(let task):
            guard !task.isCompleted, let step = task.nextStep else { return nil }
            return MenuBarCurrentStep(target: .task(task.id), title: task.title, owner: StepList(steps: task.steps), step: step)
        case .queueItem(let queue, let item):
            guard !item.isCompleted, let step = item.nextStep else { return nil }
            return MenuBarCurrentStep(
                target: .queueItem(queueID: queue.id, itemID: item.id), title: item.title,
                owner: StepList(steps: item.steps), step: step
            )
        }
    }
}

struct MenuBarCurrentStep: Equatable {
    let target: TimerTarget
    let title: String
    let owner: StepList
    let step: TaskStep
}

extension PomodoroPhase {
    var isMenuBarBreak: Bool { self == .breakTime || self == .breakOver }
}
#endif
