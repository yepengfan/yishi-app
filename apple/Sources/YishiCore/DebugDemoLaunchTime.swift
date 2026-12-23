#if DEBUG
import Foundation

/// A fixed local start time for demo launches, so UI tests read the same Today and Later at any time of day.
public enum DemoLaunchTime {
    private static let clockPrefix = "--demo-clock="

    /// `--demo-clock=HH:MM` starts at that local time on the launch day, and `--demo-morning` starts at 10:00.
    /// Returns nil when neither argument is present, so the demo keeps the real time.
    public static func start(arguments: [String], launchDate: Date, calendar: Calendar = .current) -> Date? {
        let time: (hour: Int, minute: Int)
        if let argument = arguments.last(where: { $0.hasPrefix(clockPrefix) }) {
            let parts = argument.dropFirst(clockPrefix.count).split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else {
                preconditionFailure("\(argument) must give a local time as HH:MM.")
            }
            time = (parts[0], parts[1])
        } else if arguments.contains("--demo-morning") {
            time = (10, 0)
        } else {
            return nil
        }
        return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: launchDate)
    }
}
#endif
