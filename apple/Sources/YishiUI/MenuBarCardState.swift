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

    var currentStep: (task: TaskItem, step: TaskStep)? {
        guard case let .timer(phase, .task(task)) = self, !phase.isMenuBarBreak, !task.isCompleted,
              let step = task.nextStep else { return nil }
        return (task, step)
    }
}

extension PomodoroPhase {
    var isMenuBarBreak: Bool { self == .breakTime || self == .breakOver }
}
#endif
