import SwiftUI
import YishiCore

/// Usual bedtime and wake time, which the day replay draws as sleep.
struct SleepSettingsSection: View {
    let engine: PomodoroEngine

    var body: some View {
        Section {
            picker(Text("Usual Bedtime", bundle: .module), minutes: bedtime, id: "sleep-bedtime")
            picker(Text("Usual Wake Time", bundle: .module), minutes: wakeTime, id: "sleep-wake-time")
        } header: {
            Text("Sleep", bundle: .module)
        } footer: {
            Text("Used in Replay Day. Set both to the same time to leave sleep out.", bundle: .module)
        }
    }

    private func picker(_ title: Text, minutes: Binding<Int>, id: String) -> some View {
        DatePicker(selection: Self.date(minutes), displayedComponents: .hourAndMinute) { title }
            // A wall-clock time has no day, so the picker works on a fixed one without daylight saving.
            .environment(\.timeZone, .gmt)
            .accessibilityIdentifier(id)
    }

    /// Minutes after midnight as a time on the reference day in GMT.
    static func date(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding {
            Date(timeIntervalSinceReferenceDate: TimeInterval(minutes.wrappedValue * 60))
        } set: {
            minutes.wrappedValue = Int(($0.timeIntervalSinceReferenceDate / 60).rounded(.down))
        }
    }

    private var bedtime: Binding<Int> {
        Binding { engine.settings.sleep.bedtime } set: {
            engine.settings.sleep = SleepSchedule(bedtime: $0, wakeTime: engine.settings.sleep.wakeTime)
        }
    }

    private var wakeTime: Binding<Int> {
        Binding { engine.settings.sleep.wakeTime } set: {
            engine.settings.sleep = SleepSchedule(bedtime: engine.settings.sleep.bedtime, wakeTime: $0)
        }
    }
}
