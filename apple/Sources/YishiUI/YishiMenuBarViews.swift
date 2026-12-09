#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

/// Compact live timer label shared by the macOS MenuBarExtra host targets.
public struct YishiMenuBarTimerLabel: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Bindable private var engine: PomodoroEngine

    public init(engine: PomodoroEngine) {
        self.engine = engine
    }

    public var body: some View {
        if engine.phase == .ready {
            Image(systemName: "timer")
        } else {
            TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { context in
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                    if let timeText = engine.menuBarCompactTimeText(at: context.date) {
                        Text(timeText)
                            .monospacedDigit()
                    }
                }
                .onChange(of: context.date) { _, newDate in
                    engine.tick(at: newDate)
                }
            }
        }
    }
}

/// Quick Pomodoro menu bar controls shared by the macOS MenuBarExtra host targets.
public struct YishiMenuBarControlsView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Bindable private var engine: PomodoroEngine

    public init(engine: PomodoroEngine) {
        self.engine = engine
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 1)) { context in
            let now = context.date
            let phase = engine.effectivePhase(at: now)

            Group {
                if let task = engine.selectedTask {
                    Text(task.title)
                        .font(.headline)
                }

                Text(engine.displayTimeText(at: now))
                    .monospacedDigit()

                Divider()

                switch phase {
                case .ready:
                    Button("Start Focus") {
                        engine.startFocus()
                    }
                    .disabled(engine.selectedTask == nil || engine.selectedTask?.isCompleted == true)
                case .focusing:
                    Button("Pause") {
                        engine.pauseFocus()
                    }
                    Button("Complete Session") {
                        engine.finishSession(outcome: .completed)
                    }
                    Button("Log as Interrupted") {
                        engine.finishSession(outcome: .interrupted)
                    }
                case .paused:
                    Button("Resume") {
                        engine.resumeFocus()
                    }
                    Button("Complete Session") {
                        engine.finishSession(outcome: .completed)
                    }
                    Button("Log as Interrupted") {
                        engine.finishSession(outcome: .interrupted)
                    }
                case .overrun:
                    Button("Log & Start 5m Break") {
                        engine.logAndStartBreak()
                    }
                    Button("Log & Complete Task") {
                        engine.logAndCompleteTask()
                    }
                    Button("Log & Continue Focus") {
                        engine.logAndContinueFocus()
                    }
                case .breakTime:
                    Button("Start Next Focus") {
                        engine.startFocus()
                    }
                    Button("Skip Break") {
                        engine.skipBreak()
                    }
                }

                Divider()

                Button("Quit Yishi") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
            }
        }
    }
}
#endif
