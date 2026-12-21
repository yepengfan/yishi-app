#if os(macOS)
import SwiftUI

struct ScheduleCommandActions {
    let previous: () -> Void
    let next: () -> Void
    let today: () -> Void
    let showPicker: () -> Void
    /// Nil while the day on screen has not ended.
    let replay: (() -> Void)?
}

extension FocusedValues {
    @Entry var scheduleCommands: ScheduleCommandActions?
}

public struct ScheduleCommands: Commands {
    @FocusedValue(\.scheduleCommands) private var actions

    public init() {}

    public var body: some Commands {
        CommandGroup(after: .toolbar) {
            if let actions {
                Button(action: actions.previous) { Text("Previous Day", bundle: .module) }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                Button(action: actions.next) { Text("Next Day", bundle: .module) }
                    .keyboardShortcut(.rightArrow, modifiers: .command)
                Button(action: actions.today) { Text("Today", bundle: .module) }
                    .keyboardShortcut("t", modifiers: .command)
                Button(action: actions.showPicker) { Text("Go to Date", bundle: .module) }
                    .keyboardShortcut("t", modifiers: [.shift, .command])
            }
            Button { actions?.replay?() } label: { Text("Replay Day", bundle: .module) }
                .disabled(actions?.replay == nil)
        }
    }
}

struct ScheduleInspectorButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button(String(localized: "Show Breakdown", bundle: .module), systemImage: "sidebar.trailing") {
            isPresented.toggle()
        }
        .labelStyle(.iconOnly)
        .accessibilityIdentifier("schedule-breakdown-open")
    }
}
#endif
