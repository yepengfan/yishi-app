import Foundation
import SwiftUI
import YishiCore

#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

/// Coordinates iOS Lock Screen and Dynamic Island Live Activity updates from `PomodoroEngine` snapshots.
@MainActor
public protocol FocusLiveActivityCoordinating: AnyObject {
    func sync(_ snapshot: FocusLiveActivitySnapshot?)
}

/// No-op coordinator used on non-iOS platforms and SwiftUI previews.
@MainActor
public final class NoOpFocusLiveActivityCoordinator: FocusLiveActivityCoordinating {
    public init() {}

    public func sync(_ snapshot: FocusLiveActivitySnapshot?) {
        _ = snapshot
    }
}

#if os(iOS) && canImport(ActivityKit)
/// Production ActivityKit coordinator with serialized, coalesced updates and safe authorization handling.
@MainActor
public final class ActivityKitFocusCoordinator: FocusLiveActivityCoordinating {
    private var lastAppliedSnapshot: FocusLiveActivitySnapshot?
    private var hasSyncedOnce: Bool = false
    private var pendingSnapshot: FocusLiveActivitySnapshot?
    private var hasPendingUpdate: Bool = false
    private var isProcessing: Bool = false

    public init() {}

    public func sync(_ snapshot: FocusLiveActivitySnapshot?) {
        if hasSyncedOnce && snapshot == lastAppliedSnapshot && !hasPendingUpdate {
            return
        }

        pendingSnapshot = snapshot
        hasPendingUpdate = true

        guard !isProcessing else { return }
        isProcessing = true
        Task { @MainActor [weak self] in
            await self?.drainQueue()
        }
    }

    private func drainQueue() async {
        defer { isProcessing = false }

        while hasPendingUpdate {
            let nextSnapshot = pendingSnapshot
            hasPendingUpdate = false

            if hasSyncedOnce && nextSnapshot == lastAppliedSnapshot {
                continue
            }

            await Self.applySnapshot(nextSnapshot)
            lastAppliedSnapshot = nextSnapshot
            hasSyncedOnce = true
        }
    }

    private nonisolated static func applySnapshot(_ snapshot: FocusLiveActivitySnapshot?) async {
        guard let snapshot else {
            await endAllActivities()
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            await endAllActivities()
            return
        }

        let contentState = FocusActivityAttributes.ContentState(snapshot: snapshot)
        let staleDate: Date? = snapshot.mode == .focusing ? snapshot.plannedEndAt : nil
        let content = ActivityContent(state: contentState, staleDate: staleDate)

        let existing = Activity<FocusActivityAttributes>.activities
        if let matching = existing.first(where: {
            $0.attributes.sessionID == snapshot.sessionID &&
                ($0.activityState == .active || $0.activityState == .stale)
        }) {
            // End any stale duplicate activities before updating the active one.
            for activity in existing where activity.id != matching.id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            await matching.update(content)
            return
        }

        await endAllActivities()

        let attributes = FocusActivityAttributes(sessionID: snapshot.sessionID)
        do {
            _ = try Activity<FocusActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            // Live Activities can fail when backgrounded or restricted by system policy; fail silently.
        }
    }

    private nonisolated static func endAllActivities() async {
        for activity in Activity<FocusActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif

/// SwiftUI view modifier binding `PomodoroEngine` state changes to a `FocusLiveActivityCoordinating` instance.
public struct FocusLiveActivitySyncModifier: ViewModifier {
    private let engine: PomodoroEngine
    private let coordinator: any FocusLiveActivityCoordinating
    @Environment(\.scenePhase) private var scenePhase

    public init(
        engine: PomodoroEngine,
        coordinator: any FocusLiveActivityCoordinating
    ) {
        self.engine = engine
        self.coordinator = coordinator
    }

    public func body(content: Content) -> some View {
        let snapshot = engine.liveActivitySnapshot(at: engine.currentDate)

        content
            .onAppear {
                engine.tick()
                coordinator.sync(engine.liveActivitySnapshot(at: engine.currentDate))
            }
            .onChange(of: snapshot) { _, newSnapshot in
                coordinator.sync(newSnapshot)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    engine.tick()
                    coordinator.sync(engine.liveActivitySnapshot(at: engine.currentDate))
                }
            }
            .task(id: snapshot?.autoTransitionDate) {
                guard let transitionDate = snapshot?.autoTransitionDate else { return }
                let delay = transitionDate.timeIntervalSinceNow
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard !Task.isCancelled else { return }
                engine.tick()
                coordinator.sync(engine.liveActivitySnapshot(at: engine.currentDate))
            }
    }
}

public extension View {
    /// Synchronizes `PomodoroEngine` focus state with the provided Live Activity coordinator.
    func syncFocusLiveActivity(
        engine: PomodoroEngine,
        coordinator: any FocusLiveActivityCoordinating
    ) -> some View {
        modifier(FocusLiveActivitySyncModifier(engine: engine, coordinator: coordinator))
    }
}
