import Foundation
import Observation
import UserNotifications
import YishiCore

struct TaskReminderReveal: Equatable {
    let id = UUID()
    let taskIDs: [UUID]
}

/// Schedules device reminders and routes system notification responses.
@MainActor
@Observable
public final class TaskReminderCoordinator: NSObject, UNUserNotificationCenterDelegate {
    private nonisolated static let categoryID = "yishi.task-reminder"
    private nonisolated static let mergedCategoryID = "yishi.task-reminder.merged"
    private nonisolated static let breakCategoryID = "yishi.break-over"
    private nonisolated static let startID = "yishi.reminder.start"
    private nonisolated static let completeID = "yishi.reminder.complete"
    private nonisolated static let taskIDKey = "taskID"
    private nonisolated static let fireDateKey = "fireDate"
    private nonisolated static let deliveryDateKey = "deliveryDate"
    private nonisolated static let membersKey = "members"
    private static let permissionRequestedKey = "taskReminderPermissionRequested"

    public private(set) var requestToOpen: UUID?
    public private(set) var requestToOpenBreak: UUID?
    private(set) var requestToReveal: TaskReminderReveal?
    public private(set) var authorizationDenied = false

    private let engine: PomodoroEngine
    private let center: UNUserNotificationCenter
    private var needsReconciliation = false
    private var reconciling = false
    private var pendingBreak: BreakContext?
    private var revealedRequestID: UUID?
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
            UNNotificationCategory(identifier: Self.mergedCategoryID, actions: [], intentIdentifiers: []),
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

    func takeRevealRequest() -> TaskReminderReveal? {
        guard let requestToReveal, requestToReveal.id != revealedRequestID else { return nil }
        revealedRequestID = requestToReveal.id
        return requestToReveal
    }

    public func refreshAuthorization() async {
        authorizationDenied = await center.notificationSettings().authorizationStatus == .denied
        reconcile()
    }

    private func observeTasks() {
        withObservationTracking {
            _ = engine.tasks
            _ = engine.sessions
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
        let delivered = await center.deliveredNotifications().compactMap { Self.reminderRequest($0.request) }
        let requests = await center.pendingNotificationRequests()
        let decoded = requests.compactMap { notification in
            Self.reminderRequest(notification).map { (notification: notification, request: $0) }
        }
        let pending = decoded.compactMap { Self.currentReminderRequest($0.request, matching: $0.notification) }
        let knownIDs = Set(pending.map(\.id))
        let tasks = engine.tasks
        let desired = TaskReminderRequest.desired(
            for: tasks, sessions: engine.sessions, after: engine.currentDate, pending: decoded.map(\.request)
        )
        let changes = TaskReminderChanges(
            desired: desired, pending: pending,
            otherPendingIDs: requests.map(\.identifier).filter { !knownIDs.contains($0) },
            hasPendingBreak: requests.contains { $0.content.categoryIdentifier == Self.breakCategoryID }
        )
        center.removePendingNotificationRequests(withIdentifiers: changes.cancel)
        let taskByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let obsolete = delivered.filter { !$0.hasCurrentMember(in: taskByID) }
        center.removeDeliveredNotifications(withIdentifiers: obsolete.map(\.id))
        await reconcileBreak()
        #if os(iOS)
        await announceRecordedMindfulBreak()
        #endif
        for request in changes.schedule where request.fireDate > engine.currentDate {
            guard !needsReconciliation else { return }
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

    private nonisolated static func notification(for request: TaskReminderRequest) throws -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.sound = .default
        if let member = request.members.first, request.members.count == 1 {
            content.title = member.title
            content.body = String(localized: "Task Reminder", bundle: .module)
            content.categoryIdentifier = categoryID
            content.userInfo = [taskIDKey: member.taskID.uuidString, fireDateKey: member.fireDate.timeIntervalSinceReferenceDate]
        } else {
            let count = request.members.count
            let language = Bundle.module.preferredLocalizations.first ?? "en"
            content.title = String(localized: "\(count) tasks due", bundle: .module)
            content.body = request.members.map(\.title).formatted(.list(type: .and, width: .standard).locale(
                Locale(identifier: language)
            ))
            content.categoryIdentifier = mergedCategoryID
            content.userInfo = [membersKey: try PropertyListEncoder().encode(request.members)]
        }
        content.userInfo[deliveryDateKey] = request.fireDate.timeIntervalSinceReferenceDate
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let components = utc.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: request.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: request.id, content: content, trigger: trigger)
    }

    private nonisolated static func currentReminderRequest(
        _ request: TaskReminderRequest, matching pending: UNNotificationRequest
    ) -> TaskReminderRequest? {
        guard request.id == pending.identifier,
              let current = try? notification(for: request),
              pending.content.title == current.content.title, pending.content.body == current.content.body else { return nil }
        return request
    }

    private nonisolated static func reminderRequest(_ request: UNNotificationRequest) -> TaskReminderRequest? {
        let deliveryDate = (request.content.userInfo[deliveryDateKey] as? Double).map(Date.init(timeIntervalSinceReferenceDate:))
        if request.content.categoryIdentifier == mergedCategoryID {
            guard let encoded = request.content.userInfo[membersKey] as? Data,
                  let members = try? PropertyListDecoder().decode([TaskReminderRequest.Member].self, from: encoded) else {
                return nil
            }
            return TaskReminderRequest(mergedMembers: members, deliveryDate: deliveryDate)
        }
        guard request.content.categoryIdentifier == categoryID,
              let id = (request.content.userInfo[taskIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let seconds = request.content.userInfo[fireDateKey] as? Double else { return nil }
        return TaskReminderRequest(
            taskID: id, title: request.content.title, fireDate: Date(timeIntervalSinceReferenceDate: seconds),
            deliveryDate: deliveryDate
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
        switch content.categoryIdentifier {
        case Self.categoryID, Self.mergedCategoryID:
            await reconcile()
            return [.banner, .list, .sound]
        default:
            return []
        }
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
            if let request { routeTaskReminderResponse(request, action: action) }
        }
    }

    private func routeTaskReminderResponse(_ request: TaskReminderRequest, action: String) {
        guard let taskID = request.taskID else {
            if action == UNNotificationDefaultActionIdentifier {
                requestToReveal = TaskReminderReveal(taskIDs: request.members.map(\.taskID))
            }
            return
        }
        switch action {
        case Self.startID, UNNotificationDefaultActionIdentifier:
            requestToOpen = taskID
        case Self.completeID:
            _ = engine.completeTask(taskID)
        default:
            break
        }
    }

    #if DEBUG && os(macOS)
    public func deliveredTaskReminders(since start: Date) async -> [UNNotificationRequest] {
        let notifications = await center.deliveredNotifications()
        let tasks = Dictionary(engine.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return notifications.filter { notification in
            notification.date >= start && Self.reminderRequest(notification.request)?.hasCurrentMember(in: tasks) == true
        }.map(\.request)
    }

    public func respondToDeliveredTaskReminder(
        _ notification: UNNotificationRequest, action: String = UNNotificationDefaultActionIdentifier
    ) {
        if let request = Self.reminderRequest(notification) {
            center.removeDeliveredNotifications(withIdentifiers: [notification.identifier])
            routeTaskReminderResponse(request, action: action)
        }
    }
    #endif
}
