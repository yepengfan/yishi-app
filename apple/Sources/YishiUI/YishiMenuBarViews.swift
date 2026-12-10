#if os(macOS)
import AppKit
import SwiftUI
import YishiCore

/// Compact live timer label shared by the macOS MenuBarExtra host targets.
public struct YishiMenuBarTimerLabel: View {
    @Bindable private var engine: PomodoroEngine
    @State private var timeText: String?

    public init(engine: PomodoroEngine) {
        self.engine = engine
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "timer")
            if engine.phase != .ready, let timeText {
                Text(timeText)
                    .monospacedDigit()
            }
        }
        // A TimelineView inside the MenuBarExtra label can trigger a status-item redraw loop.
        .task(id: engine.phase) {
            while !Task.isCancelled {
                let now = engine.currentDate
                engine.tick(at: now)
                timeText = engine.menuBarCompactTimeText(at: now)
                guard engine.phase != .ready else { return }
                do {
                    try await Task.sleep(for: .seconds(MenuBarTimerRefresh.delayToNextSecond(after: engine.currentDate)))
                } catch {
                    return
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
                if let target = engine.currentFocusTarget {
                    Text(target.title)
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
                    .disabled(!engine.canStartFocus)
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
