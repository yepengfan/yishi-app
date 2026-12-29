#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation
import OSLog
import UIKit
import YishiCore

/// Production ActivityKit coordinator with serialized, coalesced updates and safe authorization handling.
@MainActor
public final class ActivityKitFocusCoordinator: FocusLiveActivityCoordinating {
    private typealias FocusActivity = Activity<FocusActivityAttributes>

    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "live-activity")

    private let authorization = ActivityAuthorizationInfo()
    private let store = FocusActivityRecordStore()
    private lazy var queue = FocusLiveActivitySyncQueue { [weak self] in await self?.apply($0) }
    private var systemTasks: [Task<Void, Never>] = []
    private var latestSnapshot: FocusLiveActivitySnapshot?
    private var watchedID: String?
    private var watchTask: Task<Void, Never>?
    /// The person can remove an activity only outside the app. One that goes before that was removed by the system.
    private var wasLeftWhileWatching = false

    public init() {
        let enablement = authorization.activityEnablementUpdates
        let resignations = NotificationCenter.default
            .notifications(named: UIApplication.willResignActiveNotification).map { _ in }
        systemTasks = [
            Task { [store] in
                for await isEnabled in enablement where !isEnabled {
                    store.record = nil
                }
            },
            Task { [weak self] in
                for await _ in resignations {
                    self?.wasLeftWhileWatching = self?.watchedID != nil
                }
            }
        ]
    }

    isolated deinit {
        systemTasks.forEach { $0.cancel() }
        watchTask?.cancel()
    }

    public func sync(_ snapshot: FocusLiveActivitySnapshot?) {
        latestSnapshot = snapshot
        queue.sync(snapshot)
    }

    public func waitForUpdates() async {
        await queue.waitUntilIdle()
    }

    /// Makes ActivityKit show `snapshot`. Leaves an activity that already shows it untouched.
    private func apply(_ snapshot: FocusLiveActivitySnapshot?) async {
        guard let snapshot else {
            store.record = nil
            await endActivities()
            return
        }
        guard authorization.areActivitiesEnabled else {
            Self.logger.notice("Live Activity not shown: Live Activities are off for this app")
            store.record = nil
            await endActivities()
            return
        }

        let content = ActivityContent(
            state: FocusActivityAttributes.ContentState(snapshot: snapshot), staleDate: snapshot.autoTransitionDate
        )
        let sameSession = FocusActivity.activities.filter { $0.attributes.sessionID == snapshot.sessionID }
        if let current = sameSession.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            let id = current.id
            // The first update after a launch goes out even when nothing changed. iOS may then show an island again that
            // the person swiped away.
            let isCurrent = watchedID == id
                && current.content.state == content.state && current.content.staleDate == content.staleDate
            remember(current, showing: snapshot)
            await endActivities(except: id)
            if !isCurrent {
                for activity in FocusActivity.activities where activity.id == id {
                    await activity.update(content)
                }
            }
            return
        }

        // An ended activity is still listed, and only the system ends one without removing it.
        if sameSession.contains(where: { $0.activityState == .ended }) { store.record = nil }
        noteRemoval()
        if store.record?.keepsHidden(snapshot) == true {
            Self.logger.notice("Live Activity not shown: its removal counts as the person's own")
            return
        }

        await endActivities()
        do {
            let activity = try FocusActivity.request(
                attributes: FocusActivityAttributes(sessionID: snapshot.sessionID), content: content, pushType: nil
            )
            remember(activity, showing: snapshot)
        } catch let error as ActivityAuthorizationError {
            // The next sync retries, at the latest when the app becomes active.
            Self.logger.error("Live Activity request failed: \(String(describing: error), privacy: .public)")
        } catch {
            let error = error as NSError
            Self.logger.error("Live Activity request failed: \(error.domain, privacy: .public) \(error.code)")
        }
    }

    private func remember(_ activity: FocusActivity, showing snapshot: FocusLiveActivitySnapshot) {
        if var record = store.record, record.activityID == activity.id {
            record.snapshot = snapshot
            store.record = record
        } else {
            store.record = FocusActivityRecord(
                activityID: activity.id, requestedAt: .now, snapshot: snapshot
            )
        }
        watch(activity)
    }

    /// Notes the removal of the activity, or its end, as soon as the app can see it.
    private func watch(_ activity: FocusActivity) {
        guard watchedID != activity.id else { return }
        watchTask?.cancel()
        let id = activity.id
        let updates = activity.activityStateUpdates
        watchedID = id
        wasLeftWhileWatching = false
        watchTask = Task { [weak self] in
            for await state in updates {
                guard let self, store.record?.activityID == id else { return }
                switch state {
                case .ended:
                    store.record = nil
                case .dismissed:
                    noteRemoval()
                    // Right after a launch the system can still remove one from before an update or a restart.
                    if !wasLeftWhileWatching { queue.sync(latestSnapshot) }
                default:
                    break
                }
            }
        }
    }

    private func noteRemoval() {
        guard var record = store.record else { return }
        record.noteRemoval(at: .now, couldBeDismissed: wasLeftWhileWatching && watchedID == record.activityID)
        store.record = authorization.areActivitiesEnabled ? record : nil
    }

    private func endActivities(except id: String? = nil) async {
        for activity in FocusActivity.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
