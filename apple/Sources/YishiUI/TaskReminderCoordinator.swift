import Foundation
import Observation
import UserNotifications
import YishiCore

/// Schedules the device's task reminders and routes the two system notification actions.
@MainActor
@Observable
public final class TaskReminderCoordinator: NSObject, UNUserNotificationCenterDelegate {
    private nonisolated static let categoryID = "yishi.task-reminder"
    private nonisolated static let startID = "yishi.reminder.start"
    private nonisolated static let completeID = "yishi.reminder.complete"
    private nonisolated static let taskIDKey = "taskID"
    private nonisolated static let fireDateKey = "fireDate"
    private static let permissionRequestedKey = "taskReminderPermissionRequested"

    public private(set) var requestToOpen: UUID?
    public private(set) var authorizationDenied = false

    private let engine: PomodoroEngine
    private let center: UNUserNotificationCenter
    private var needsReconciliation = false
    private var reconciling = false

    public init(engine: PomodoroEngine) {
        self.engine = engine
        center = .current()
        super.init()
        center.delegate = self
        let start = UNNotificationAction(
            identifier: Self.startID,
            title: String(localized: "Start Timer", bundle: .module),
            options: [.foreground]
        )
        let complete = UNNotificationAction(
            identifier: Self.completeID,
            title: String(localized: "Mark Complete", bundle: .module)
        )
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.categoryID, actions: [start, complete], intentIdentifiers: [])
        ])
        observeTasks()
    }

    public func clearOpenRequest() {
        requestToOpen = nil
    }

    public func refreshAuthorization() async {
        authorizationDenied = await center.notificationSettings().authorizationStatus == .denied
        reconcile()
    }

    private func observeTasks() {
        withObservationTracking {
            _ = engine.tasks
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTasks() }
        }
        reconcile()
    }

    private func reconcile() {
        needsReconciliation = true
        guard !reconciling else { return }
        reconciling = true
        Task {
            while needsReconciliation {
                needsReconciliation = false
                await reconcileOnce()
            }
            reconciling = false
        }
    }

    private func reconcileOnce() async {
        var authorization = await center.notificationSettings().authorizationStatus
        if authorization == .notDetermined,
           engine.incompleteTasks.contains(where: { $0.deadline != nil && $0.reminder != nil }),
           !UserDefaults.standard.bool(forKey: Self.permissionRequestedKey) {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                UserDefaults.standard.set(true, forKey: Self.permissionRequestedKey)
            } catch {
                return
            }
            authorization = await center.notificationSettings().authorizationStatus
        }
        authorizationDenied = authorization == .denied
        let canSchedule = authorization == .authorized || authorization == .provisional
        guard canSchedule else { return }

        let pending = await center.pendingNotificationRequests().compactMap(Self.reminderRequest)
        let delivered = await center.deliveredNotifications().compactMap { Self.reminderRequest($0.request) }
        let tasks = engine.tasks
        let desired = TaskReminderRequest.desired(for: tasks, after: engine.currentDate)
        let changes = TaskReminderChanges(desired: desired, pending: pending)
        center.removePendingNotificationRequests(withIdentifiers: changes.cancel)
        let taskByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let obsolete = delivered.filter { request in
            guard let task = taskByID[request.taskID], let fireDate = task.reminderFireDate() else { return true }
            return task.title != request.title || abs(fireDate.timeIntervalSince(request.fireDate)) >= 1
        }
        center.removeDeliveredNotifications(withIdentifiers: obsolete.map(\.id))
        for request in changes.schedule where request.fireDate > engine.currentDate {
            do {
                try await center.add(Self.notification(for: request))
            } catch {
                // The reminder remains in the task and is retried on the next reconciliation.
                continue
            }
        }
    }

    private static func notification(for request: TaskReminderRequest) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = String(localized: "Task Reminder", bundle: .module)
        content.sound = .default
        content.categoryIdentifier = categoryID
        content.userInfo = [taskIDKey: request.taskID.uuidString, fireDateKey: request.fireDate.timeIntervalSinceReferenceDate]
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let components = utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: request.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: request.id, content: content, trigger: trigger)
    }

    private nonisolated static func reminderRequest(_ request: UNNotificationRequest) -> TaskReminderRequest? {
        guard request.content.categoryIdentifier == categoryID,
              let id = (request.content.userInfo[taskIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let seconds = request.content.userInfo[fireDateKey] as? Double else { return nil }
        return TaskReminderRequest(
            taskID: id, title: request.content.title, fireDate: Date(timeIntervalSinceReferenceDate: seconds)
        )
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.content.categoryIdentifier == Self.categoryID ? [.banner, .list, .sound] : []
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let request = Self.reminderRequest(response.notification.request)
        let action = response.actionIdentifier
        Task { @MainActor in
            // UIKit can update background snapshots when the notification callback finishes.
            defer { completionHandler() }
            guard let request else { return }
            switch action {
            case Self.startID, UNNotificationDefaultActionIdentifier:
                requestToOpen = request.taskID
            case Self.completeID:
                _ = engine.completeTask(request.taskID)
            default:
                break
            }
        }
    }
}
