import Foundation
import SwiftUI
import YishiCore

/// Coordinates iOS Lock Screen and Dynamic Island Live Activity updates from `PomodoroEngine` snapshots.
@MainActor
public protocol FocusLiveActivityCoordinating: AnyObject {
    func sync(_ snapshot: FocusLiveActivitySnapshot?)
    func waitForUpdates() async
}

public extension FocusLiveActivityCoordinating {
    func waitForUpdates() async {}
}

/// No-op coordinator used on non-iOS platforms and SwiftUI previews.
@MainActor
public final class NoOpFocusLiveActivityCoordinator: FocusLiveActivityCoordinating {
    public init() {}

    public func sync(_ snapshot: FocusLiveActivitySnapshot?) {
        _ = snapshot
    }
}

/// Serialized queue that coalesces to the latest snapshot. Applying the same snapshot again must be harmless,
/// because the system can remove an activity without a change in the timer.
@MainActor
final class FocusLiveActivitySyncQueue {
    private let applyHandler: @Sendable (FocusLiveActivitySnapshot?) async -> Void
    private var pendingSnapshot: FocusLiveActivitySnapshot?
    private var hasPendingUpdate: Bool = false
    private var activeTask: Task<Void, Never>?

    init(applyHandler: @escaping @Sendable (FocusLiveActivitySnapshot?) async -> Void) {
        self.applyHandler = applyHandler
    }

    func sync(_ snapshot: FocusLiveActivitySnapshot?) {
        pendingSnapshot = snapshot
        hasPendingUpdate = true

        guard activeTask == nil else { return }
        activeTask = Task { @MainActor [weak self] in
            await self?.drainQueue()
        }
    }

    /// Awaits completion of any in-flight drain loop (used by deterministic tests).
    func waitUntilIdle() async {
        await activeTask?.value
    }

    private func drainQueue() async {
        while hasPendingUpdate {
            hasPendingUpdate = false
            await applyHandler(pendingSnapshot)
        }
        activeTask = nil
    }
}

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
        let snapshot = engine.systemLiveActivitySnapshot()

        content
            .onAppear(perform: refresh)
            .onChange(of: snapshot) { _, newSnapshot in
                if engine.storageStatus.isReady { coordinator.sync(newSnapshot) }
            }
            .onChange(of: engine.storageStatus.isReady, refresh)
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active { refresh() }
            }
    }

    /// The activity stays as it is until the data file is open and the timer is known.
    private func refresh() {
        guard engine.storageStatus.isReady else { return }
        engine.tick()
        coordinator.sync(engine.systemLiveActivitySnapshot())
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
