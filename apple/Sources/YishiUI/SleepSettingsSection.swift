import SwiftUI
import YishiCore

/// Usual bedtime and wake time, which the day replay draws as sleep.
struct SleepSettingsSection: View {
    let engine: PomodoroEngine

    var body: some View {
        Section {
            PicturedRow {
                SleepDayPicture(sleep: engine.settings.sleep)
            } row: {
                picker(
                    String(localized: "Bedtime", bundle: .module), systemImage: "moon", minutes: bedtime, id: "sleep-bedtime"
                )
            }
            picker(
                String(localized: "Wake Up", bundle: .module), systemImage: "sunrise", minutes: wakeTime, id: "sleep-wake-time"
            )
        } footer: {
            if engine.settings.sleep.isEmpty {
                Text("Replay Day leaves sleep out.", bundle: .module)
            } else {
                Text("Used in Replay Day.", bundle: .module)
            }
        }
    }

    private func picker(_ title: String, systemImage: String, minutes: Binding<Int>, id: String) -> some View {
        DatePicker(selection: Self.date(minutes), displayedComponents: .hourAndMinute) {
            SettingsLabel(title: title, systemImage: systemImage)
        }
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
