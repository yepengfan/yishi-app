import Foundation
@preconcurrency import UserNotifications
import YishiCore

/// The system notification of a task reminder, and the way back from it. The pending notifications are the only place
/// that keeps a postponed reminder, so they carry everything that a reconciliation needs.
extension TaskReminderCoordinator {
    private nonisolated static let deliveryDateKey = "deliveryDate"
    private nonisolated static let membersKey = "members"

    nonisolated static func notification(for request: TaskReminderRequest) throws -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.sound = .default
        if let member = request.members.first, request.members.count == 1 {
            content.title = member.title
            content.body = member.due.map { dueText(for: $0, on: request.fireDate) } ?? ""
            content.categoryIdentifier = categoryID
        } else {
            let count = request.members.count
            let language = Bundle.module.preferredLocalizations.first ?? "en"
            content.title = String(localized: "\(count) tasks due", bundle: .module)
            content.body = request.members.map(\.title).formatted(.list(type: .and, width: .standard).locale(
                Locale(identifier: language)
            ))
            content.categoryIdentifier = mergedCategoryID
        }
        content.userInfo = [membersKey: try PropertyListEncoder().encode(request.members)]
        content.userInfo[deliveryDateKey] = request.fireDate.timeIntervalSinceReferenceDate
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let components = utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: request.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: request.id, content: content, trigger: trigger)
    }

    /// When the task is due, in words that are right on the day of delivery.
    nonisolated static func dueText(
        for due: TaskReminderRequest.Due, on delivery: Date, calendar: Calendar = .autoupdatingCurrent, bundle: Bundle = .module
    ) -> String {
        let date = due.isAllDay ? TaskItem.localDate(forEncodedAllDay: due.date, calendar: calendar) : due.date
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: delivery), to: calendar.startOfDay(for: date)
        ).day
        let day = date.formatted(Date.FormatStyle(
            locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar, timeZone: calendar.timeZone
        ).month(.abbreviated).day())
        let time = FocusText.time(date, calendar: calendar)
        switch (days, due.isAllDay) {
        case (0, true): return String(localized: "Due today", bundle: bundle)
        case (1, true): return String(localized: "Due tomorrow", bundle: bundle)
        case (_, true): return String(localized: "Due \(day)", bundle: bundle)
        case (0, false):
            return String(localized: "task-reminder.due-today", defaultValue: "Due today at \(time)", bundle: bundle)
        case (1, false):
            return String(localized: "task-reminder.due-tomorrow", defaultValue: "Due tomorrow at \(time)", bundle: bundle)
        default:
            return String(localized: "task-reminder.due-day", defaultValue: "Due \(day) at \(time)", bundle: bundle)
        }
    }

    nonisolated static func currentReminderRequest(
        _ request: TaskReminderRequest, matching pending: UNNotificationRequest
    ) -> TaskReminderRequest? {
        guard request.id == pending.identifier,
              let current = try? notification(for: request),
              pending.content.title == current.content.title, pending.content.body == current.content.body else { return nil }
        return request
    }

    nonisolated static func reminderRequest(_ request: UNNotificationRequest) -> TaskReminderRequest? {
        guard [categoryID, mergedCategoryID].contains(request.content.categoryIdentifier) else { return nil }
        let userInfo = request.content.userInfo
        let deliveryDate = (userInfo[deliveryDateKey] as? Double).map(Date.init(timeIntervalSinceReferenceDate:))
        if let encoded = userInfo[membersKey] as? Data {
            guard let members = try? PropertyListDecoder().decode([TaskReminderRequest.Member].self, from: encoded) else {
                return nil
            }
            return TaskReminderRequest(members: members, deliveryDate: deliveryDate)
        }
        // A version before the postponed reminders wrote these two values for a single task.
        guard let id = (userInfo[taskIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let seconds = userInfo[fireDateKey] as? Double else { return nil }
        return TaskReminderRequest(
            taskID: id, title: request.content.title, fireDate: Date(timeIntervalSinceReferenceDate: seconds),
            deliveryDate: deliveryDate
        )
    }
}
