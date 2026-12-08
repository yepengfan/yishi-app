import SwiftUI
import YishiCore

/// Compatibility wrapper forwarding to `PlanningScreenView` (label-free 2D quadrant radar + anti-slip Next list).
public struct TasksListView: View {
    @Bindable private var engine: PomodoroEngine
    private let onSelectForFocus: (() -> Void)?

    public init(engine: PomodoroEngine, onSelectForFocus: (() -> Void)? = nil) {
        self.engine = engine
        self.onSelectForFocus = onSelectForFocus
    }

    public var body: some View {
        PlanningScreenView(engine: engine) {
            onSelectForFocus?()
        }
    }
}
