#if DEBUG
import Foundation

/// Debug-only completed tasks for `--demo-completed=N`: two of today and four on every day before it.
/// `--demo-later-tasks=N` adds tasks for later days: four on every day from tomorrow, the first without a time.
/// `--demo-undated-tasks=N` adds tasks without a date.
extension FocusSeedData {
    private static let argument = "--demo-completed="
    private static let laterArgument = "--demo-later-tasks="
    private static let undatedArgument = "--demo-undated-tasks="

    /// Puts the completed tasks of the argument in the place of those in the snapshot.
    public static func seedCompletedHistory(
        in snapshot: inout FocusStoreSnapshot, now: Date, calendar: Calendar, arguments: [String]
    ) {
        guard let count = count(of: argument, in: arguments) else { return }
        snapshot.tasks.removeAll(where: \.isCompleted)
        let titles = historyTitles
        let minutes = [50, 0, 10, 75, 0, 35, 0, 100, 0, 25]
        let times = [(20, 15), (16, 40), (11, 25), (10, 0)]
        for index in 0..<count {
            let (day, slot) = index < 2 ? (0, index + 2) : ((index - 2) / 4 + 1, (index - 2) % 4)
            guard let date = calendar.date(byAdding: .day, value: -day, to: now),
                  let end = calendar.date(bySettingHour: times[slot].0, minute: times[slot].1, second: 0, of: date)
            else { continue }
            let task = TaskItem(
                id: historyID("c", index), title: titles[index % titles.count], isCompleted: true,
                createdAt: end.addingTimeInterval(-6 * 3_600), completedAt: end
            )
            snapshot.tasks.append(task)
            let seconds = Double(minutes[index % minutes.count] * 60)
            guard seconds > 0 else { continue }
            snapshot.sessions.append(FocusSession(
                id: historyID("e", index), taskID: task.id, taskTitle: task.title, startedAt: end.addingTimeInterval(-seconds),
                endedAt: end, plannedSeconds: seconds, actualSeconds: seconds, outcome: .completed
            ))
        }
    }

    public static func seedOpenTasks(
        in snapshot: inout FocusStoreSnapshot, now: Date, calendar: Calendar, arguments: [String]
    ) {
        let titles = historyTitles
        snapshot.tasks += (0..<(count(of: undatedArgument, in: arguments) ?? 0)).map { index in
            TaskItem(id: historyID("b", index), title: titles[index % titles.count], createdAt: now)
        }
        for index in 0..<(count(of: laterArgument, in: arguments) ?? 0) {
            let (day, slot) = (index / 4 + 1, index % 4)
            guard let date = calendar.date(byAdding: .day, value: day, to: now),
                  let deadline = calendar.date(bySettingHour: [0, 9, 14, 20][slot], minute: 30, second: 0, of: date)
            else { continue }
            var task = TaskItem(
                id: historyID("a", index), title: titles[index % titles.count], deadline: deadline,
                userOverrideMinutes: 25 * (slot + 1), createdAt: now
            )
            // The second task has a title that takes more than two lines.
            if index == 1 { task.title = titles.prefix(4).joined(separator: ", ") }
            if slot == 0 {
                task.deadline = TaskItem.encodedAllDayDeadline(for: date, calendar: calendar)
                task.isDueAllDay = true
            }
            snapshot.tasks.append(task)
        }
    }

    private static func count(of argument: String, in arguments: [String]) -> Int? {
        arguments.first { $0.hasPrefix(argument) }.flatMap { Int($0.dropFirst(argument.count)) }.map { max(0, $0) }
    }

    private static var historyTitles: [String] {
        [
            String(localized: "Sort the notes on wrong answers", bundle: .module),
            String(localized: "Reply to the landlord about the lease", bundle: .module),
            String(localized: "Morning planning", bundle: .module),
            String(localized: "Review shortest paths in graphs", bundle: .module),
            String(localized: "Pick up the parcel", bundle: .module),
            String(localized: "Write the weekly report for the team", bundle: .module),
            String(localized: "Reserve a table at Café Rossi", bundle: .module),
            String(localized: "Practice designing a link shortener", bundle: .module),
            String(localized: "Book the dentist", bundle: .module),
            String(localized: "Back up the photos to an external drive", bundle: .module),
        ]
    }

    private static func historyID(_ prefix: String, _ index: Int) -> UUID {
        UUID(uuidString: prefix + String(format: "0000000-0000-4000-8000-%012d", index)) ?? UUID()
    }
}
#endif
