import Foundation
import Observation
import os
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
    private nonisolated static let breakCategoryID = TimerAlertRequest.Kind.breakEnd.rawValue
    private nonisolated static let startID = "yishi.reminder.start"
    private nonisolated static let completeID = "yishi.reminder.complete"
    private nonisolated static let taskIDKey = "taskID"
    private nonisolated static let fireDateKey = "fireDate"
    private nonisolated static let deliveryDateKey = "deliveryDate"
    private nonisolated static let membersKey = "members"
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "Storage")
    private static let permissionRequestedKey = "taskReminderPermissionRequested"

    public private(set) var requestToOpen: UUID?
    public private(set) var requestToOpenBreak: UUID?
    private(set) var requestToReveal: TaskReminderReveal?
    public private(set) var authorizationDenied = false

    private let engine: PomodoroEngine
    private let center: UNUserNotificationCenter
    @ObservationIgnored private lazy var reconciliation = ReminderReconciliation { [weak self] in await self?.reconcileOnce() }
    /// Brings every other surface up to date after Mark Complete, before iOS hears that the action is done.
    @ObservationIgnored private var updateAfterCompletion: (@MainActor () async -> Void)?
    private var revealedRequestID: UUID?
    private var activationTimerDate: Date
    private var activationDeliveryDate = Date()
    private var observedTimerDeadline: Date?

    public init(engine: PomodoroEngine) {
        self.engine = engine
        center = .current()
        activationTimerDate = engine.currentDate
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
        observeTimer()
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

    public func appDidBecomeActive() async {
        activationTimerDate = engine.currentDate
        activationDeliveryDate = Date()
        await reconcileDeliveredTimerAlerts()
        await refreshAuthorization()
    }

    public func reconcileDeliveredTimerAlerts() async {
        guard engine.storageStatus.isReady else { return }
        let delivered = await center.deliveredNotifications()
        removeOlderTimerAlerts(from: delivered)
    }

    private func observeTasks() {
        withObservationTracking {
            _ = engine.tasks
            _ = engine.sessions
            _ = engine.storageStatus.isReady
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTasks() }
        }
        reconcile()
    }

    private func observeTimer() {
        let previousDeadline = observedTimerDeadline
        withObservationTracking {
            _ = engine.settings.timerAlertsEnabled
            _ = engine.phase
            _ = engine.activeSession
            _ = engine.breakContext
            _ = engine.timerAlertsAcknowledgedThrough
            observedTimerDeadline = engine.nextTransitionDate
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTimer() }
        }
        reconcile()
        if let previousDeadline, previousDeadline != observedTimerDeadline, previousDeadline <= engine.currentDate {
            // Notification Center can commit delivery after the engine has advanced to the next phase.
            Task { [weak self] in
                for delay in [0.25, 0.75, 2.0, 3.0] {
                    try? await Task.sleep(for: .seconds(delay))
                    guard let self else { return }
                    await reconcileDeliveredTimerAlerts()
                }
            }
        }
    }

    private nonisolated static func deliveredTimerAlert(_ notification: UNNotification) -> TimerAlertDelivery {
        let content = notification.request.content
        return TimerAlertDelivery(
            identifier: notification.request.identifier, categoryIdentifier: content.categoryIdentifier,
            deliveredAt: notification.date,
            fireDate: (content.userInfo[fireDateKey] as? Double).map(Date.init(timeIntervalSinceReferenceDate:))
        )
    }

    @discardableResult
    private func removeOlderTimerAlerts(from delivered: [UNNotification], presenting: TimerAlertDelivery? = nil) -> Bool {
        let action = engine.timerAlertsAcknowledgedThrough
        let changes = TimerAlertDelivery.changes(
            from: delivered.map(Self.deliveredTimerAlert),
            firedThrough: max(activationTimerDate, action ?? .distantPast),
            deliveredThrough: max(activationDeliveryDate, action.map(engine.systemDate(for:)) ?? .distantPast),
            presenting: presenting
        )
        if !changes.remove.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: changes.remove)
        }
        return changes.shouldPresent
    }

    private nonisolated static func timerAlert(from request: UNNotificationRequest) -> TimerAlertRequest? {
        let content = request.content
        guard let kind = TimerAlertRequest.Kind(rawValue: content.categoryIdentifier),
              let sessionID = (content.userInfo[taskIDKey] as? String).flatMap(UUID.init(uuidString:)),
              let seconds = content.userInfo[fireDateKey] as? Double else { return nil }
        let alert = TimerAlertRequest(
            kind: kind, sessionID: sessionID, taskTitle: content.body, fireDate: Date(timeIntervalSinceReferenceDate: seconds)
        )
        guard request.identifier == alert.id, content.title == timerAlertTitle(for: kind) else { return nil }
        return alert
    }

    private nonisolated static func timerAlertTitle(for kind: TimerAlertRequest.Kind, bundle: Bundle = .module) -> String {
        switch kind {
        case .focusEnd: String(localized: "Focus time's up", bundle: bundle)
        case .breakEnd: String(localized: "Break over", bundle: bundle)
        }
    }

    nonisolated static func notification(
        for alert: TimerAlertRequest, delay: TimeInterval, bundle: Bundle = .module
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = timerAlertTitle(for: alert.kind, bundle: bundle)
        content.body = alert.taskTitle
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = alert.kind.rawValue
        content.userInfo = [taskIDKey: alert.sessionID.uuidString, fireDateKey: alert.fireDate.timeIntervalSinceReferenceDate]
        return UNNotificationRequest(
            identifier: alert.id,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
    }

    private func reconcile() {
        reconciliation.request()
    }

    /// Returns when every alert and reminder matches the current tasks and timer.
    public func finishReconciliation() async {
        await reconciliation.finish()
    }

    public func updateAfterCompletion(_ update: @escaping @MainActor () async -> Void) {
        updateAfterCompletion = update
    }

    private func reconcileOnce() async {
        // Until the data file is open the tasks are unknown, so every request stays as it is.
        guard engine.storageStatus.isReady else { return }
        var authorization = await center.notificationSettings().authorizationStatus
        if authorization == .notDetermined,
           !engine.timerAlertChanges(pending: [:]).schedule.isEmpty
               || engine.incompleteTasks.contains(where: { $0.deadline != nil && $0.reminder != nil }),
           !UserDefaults.standard.bool(forKey: Self.permissionRequestedKey) {
            do {
                try await reconciliation.askPerson {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                }
                UserDefaults.standard.set(true, forKey: Self.permissionRequestedKey)
            } catch {
                return
            }
            authorization = await center.notificationSettings().authorizationStatus
        }
        authorizationDenied = authorization == .denied
        let canSchedule = authorization == .authorized || authorization == .provisional
        let requests = await center.pendingNotificationRequests()
        let timerRequests = requests.filter { TimerAlertRequest.Kind(rawValue: $0.content.categoryIdentifier) != nil }
        let pendingTimers = Dictionary(uniqueKeysWithValues: timerRequests.compactMap(Self.timerAlert).map { ($0.id, $0) })
        let timers = engine.timerAlertChanges(pending: pendingTimers)
        let timerIDs = Set(timerRequests.map(\.identifier))
        let obsoleteTimerIDs = timers.cancel + timerIDs.filter { pendingTimers[$0] == nil }
        center.removePendingNotificationRequests(withIdentifiers: obsoleteTimerIDs)
        let deliveredNotifications = await center.deliveredNotifications()
        removeOlderTimerAlerts(from: deliveredNotifications)
        guard canSchedule else { return }
        let delivered = deliveredNotifications.compactMap { Self.reminderRequest($0.request) }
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
            otherPendingIDs: requests.map(\.identifier).filter { !knownIDs.contains($0) && !timerIDs.contains($0) },
            reservedSlots: max(1, timers.requiredSlots)
        )
        center.removePendingNotificationRequests(withIdentifiers: changes.cancel)
        let taskByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let obsolete = delivered.filter { !$0.hasCurrentMember(in: taskByID) }
        center.removeDeliveredNotifications(withIdentifiers: obsolete.map(\.id))
        await scheduleTimerAlerts(timers.schedule)
        for request in changes.schedule where request.fireDate > engine.currentDate {
            guard !reconciliation.needsRun else { return }
            do {
                try await center.add(Self.notification(for: request))
            } catch {
                // The reminder remains in the task and is retried on the next reconciliation.
                continue
            }
        }
    }

    private func scheduleTimerAlerts(_ alerts: [TimerAlertRequest]) async {
        for alert in alerts {
            guard !reconciliation.needsRun else { return }
            let delay = engine.delay(until: alert.fireDate)
            guard delay > 0 else { continue }
            do {
                try await center.add(Self.notification(for: alert, delay: delay))
                if reconciliation.needsRun && !engine.isCurrentTimerAlert(alert) {
                    center.removePendingNotificationRequests(withIdentifiers: [alert.id])
                }
            } catch {
                center.removePendingNotificationRequests(withIdentifiers: [alert.id])
            }
        }
    }

    nonisolated static func notification(for request: TaskReminderRequest) throws -> UNNotificationRequest {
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
        if let alert = Self.timerAlert(from: notification.request) {
            return await presentTimerAlert(alert, delivery: Self.deliveredTimerAlert(notification))
        }
        switch notification.request.content.categoryIdentifier {
        case Self.categoryID, Self.mergedCategoryID:
            await reconcile()
            return [.banner, .list, .sound]
        default:
            return []
        }
    }

    private func presentTimerAlert(
        _ alert: TimerAlertRequest, delivery: TimerAlertDelivery
    ) async -> UNNotificationPresentationOptions {
        guard engine.storageStatus.isReady else { return [.banner, .list, .sound] }
        let delivered = await center.deliveredNotifications()
        guard engine.isCurrentTimerAlert(alert), removeOlderTimerAlerts(from: delivered, presenting: delivery) else { return [] }
        return [.banner, .list, .sound]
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
            // Opening a task waits for the data. Any other action has no effect while the file is closed.
            if !engine.openStorage(), action == Self.completeID || breakID != nil {
                Self.logger.notice("A reminder action had no effect because the data file cannot be opened yet")
                return
            }
            if let breakID {
                engine.tick()
                if engine.breakContext?.sessionID == breakID { requestToOpenBreak = breakID }
                return
            }
            if let request {
                routeTaskReminderResponse(request, action: action)
                if action == Self.completeID {
                    if let updateAfterCompletion { await updateAfterCompletion() } else { await finishReconciliation() }
                }
            }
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
            engine.completeReminderTask(taskID)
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
