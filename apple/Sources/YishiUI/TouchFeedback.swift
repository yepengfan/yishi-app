import SwiftUI
import YishiCore

/// Counts the presses in this app that completed something or started or stopped a timer.
/// Changes from sync, widgets, notifications and links do not pass through it.
@MainActor @Observable
final class TouchFeedback {
    private(set) var count = 0

    func press(_ engine: PomodoroEngine, _ action: () -> Void) {
        if engine.completesOrChangesTimer(action) { count += 1 }
    }
}

extension TouchFeedback? {
    /// Runs the press also where nothing counts it, as on the Mac.
    @MainActor
    func press(_ engine: PomodoroEngine, _ action: () -> Void) {
        if let self { self.press(engine, action) } else { action() }
    }
}

#if os(iOS)
extension View {
    /// The system plays its `start` and `stop` types only on Apple Watch.
    func playsTouchFeedback(_ feedback: TouchFeedback) -> some View {
        sensoryFeedback(.impact(weight: .light), trigger: feedback.count)
            .environment(feedback)
    }
}
#endif
