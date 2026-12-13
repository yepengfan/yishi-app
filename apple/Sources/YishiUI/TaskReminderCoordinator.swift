import Foundation
import Observation
import UserNotifications
import YishiCore

/// Schedules the device's task reminders and routes the two system notification actions.
@MainActor
@Observable
public final class TaskReminderCoordinator: NSObject, UNUserNotificationCenterDelegate {
    private nonisolated static let categoryID = "yishi.task-reminder"
    private nonisolated static let breakCategoryID = "yishi.break-over"
    private nonisolated static let startID = "yishi.reminder.start"
    private nonisolated static let completeID = "yishi.reminder.complete"
    private nonisolated static let taskIDKey = "taskID"
    private nonisolated static let fireDateKey = "fireDate"
    private static let permissionRequestedKey = "taskReminderPermissionRequested"

    public private(set) var requestToOpen: UUID?
    public private(set) var requestToOpenBreak: UUID?
    public private(set) var authorizationDenied = false

    private let engine: PomodoroEngine
    private let center: UNUserNotificationCenter
    private var needsReconciliation = false
    private var reconciling = false
    private var pendingBreak: BreakContext?
    #if os(iOS)
    private nonisolated static let recordedBreakKey = "mindfulBreakRecorded"
    private var announcedMindfulBreakID: UUID?
    #endif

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
            UNNotificationCategory(identifier: Self.categoryID, actions: [start, complete], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.breakCategoryID, actions: [], intentIdentifiers: [])
        ])
        observeTasks()
        observeBreak()
    }

    public func clearOpenRequest() {
        requestToOpen = nil
    }

    public func clearBreakOpenRequest() {
        requestToOpenBreak = nil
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

    private func observeBreak() {
        withObservationTracking {
            _ = engine.phase
            _ = engine.breakContext
            _ = engine.scheduledBreak
            #if os(iOS)
            _ = engine.mindfulBreakRecorder?.lastRecorded
            #endif
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeBreak() }
        }
        reconcile()
    }

    private var desiredBreak: BreakContext? {
        engine.scheduledBreak ?? (engine.phase == .breakTime ? engine.breakContext : nil)
    }

    private func reconcileBreak() async {
        let next = desiredBreak
        if let previous = pendingBreak, previous != next {
            let id = Self.breakNotificationID(for: previous)
            let finishedNaturally = engine.phase == .breakOver && engine.breakContext?.sessionID == previous.sessionID
                && engine.currentDate >= previous.endsAt
            if !finishedNaturally {
                center.removePendingNotificationRequests(withIdentifiers: [id])
                center.removeDeliveredNotifications(withIdentifiers: [id])
                pendingBreak = nil
            }
        }
        guard let next, next != pendingBreak else { return }
        let delay = engine.delay(until: next.endsAt)
        guard delay > 0 else { return }
        let notification = UNMutableNotificationContent()
        notification.title = String(localized: "Break over", bundle: .module)
        notification.body = next.taskTitle
        notification.sound = .default
        notification.categoryIdentifier = Self.breakCategoryID
        notification.userInfo = [Self.taskIDKey: next.sessionID.uuidString]
        let request = UNNotificationRequest(
            identifier: Self.breakNotificationID(for: next),
            content: notification,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        )
        do {
            try await center.add(request)
            pendingBreak = next
        } catch {
            // Try again on the next authorization or timer change.
        }
    }

    private static func breakNotificationID(for rest: BreakContext) -> String {
        "\(breakCategoryID).\(rest.sessionID.uuidString)"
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
           desiredBreak != nil || engine.incompleteTasks.contains(where: { $0.deadline != nil && $0.reminder != nil }),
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
        await reconcileBreak()
        #if os(iOS)
        await announceRecordedMindfulBreak()
        #endif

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

    #if os(iOS)
    private func announceRecordedMindfulBreak() async {
        guard let sample = engine.mindfulBreakRecorder?.lastRecorded,
              sample.id != announcedMindfulBreakID else { return }
        let baseID = "\(Self.breakCategoryID).\(sample.id.uuidString)"
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Break over", bundle: .module)
        content.body = String(localized: "Recorded in Health · \(sample.roundedMinutes) mindful minutes", bundle: .module)
        content.categoryIdentifier = Self.breakCategoryID
        content.userInfo = [Self.taskIDKey: sample.id.uuidString, Self.recordedBreakKey: true]
        content.interruptionLevel = engine.shouldPresentMindfulBreakBanner(for: sample) ? .active : .passive
        do {
            try await center.add(UNNotificationRequest(identifier: "\(baseID).mindful", content: content, trigger: nil))
            center.removePendingNotificationRequests(withIdentifiers: [baseID])
            center.removeDeliveredNotifications(withIdentifiers: [baseID])
            announcedMindfulBreakID = sample.id
        } catch {
            // Retry on the next reconciliation.
        }
    }
    #endif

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
        let content = notification.request.content
        #if os(iOS)
        if content.categoryIdentifier == Self.breakCategoryID, content.userInfo[Self.recordedBreakKey] as? Bool == true {
            return content.interruptionLevel == .passive ? [.list] : [.banner, .list]
        }
        #endif
        return content.categoryIdentifier == Self.categoryID ? [.banner, .list, .sound] : []
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let request = Self.reminderRequest(response.notification.request)
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let breakID = content.categoryIdentifier == Self.breakCategoryID
            ? (content.userInfo[Self.taskIDKey] as? String).flatMap(UUID.init(uuidString:)) : nil
        Task { @MainActor in
            // UIKit can update background snapshots when the notification callback finishes.
            defer { completionHandler() }
            if let breakID {
                engine.tick()
                if engine.breakContext?.sessionID == breakID { requestToOpenBreak = breakID }
                return
            }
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
