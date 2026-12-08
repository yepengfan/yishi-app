import SwiftUI
import YishiCore
import YishiUI

@main
struct YishiMacApp: App {
    @State private var engine = PomodoroEngine()

    var body: some Scene {
        #if os(macOS)
        WindowGroup("Yishi") {
            YishiRootView(engine: engine)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 460, height: 640)

        MenuBarExtra {
            MenuBarControlsView(engine: engine)
        } label: {
            MenuBarTimerLabel(engine: engine)
        }
        #else
        WindowGroup("Yishi") {
            YishiRootView(engine: engine)
        }
        #endif
    }
}

#if os(macOS)
private struct MenuBarTimerLabel: View {
    @Bindable var engine: PomodoroEngine

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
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

private struct MenuBarControlsView: View {
    @Bindable var engine: PomodoroEngine

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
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
