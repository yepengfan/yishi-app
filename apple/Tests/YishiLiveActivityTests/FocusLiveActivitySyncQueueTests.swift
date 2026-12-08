import Foundation
import Testing
import YishiCore
@testable import YishiLiveActivity

private actor ApplyRecorder {
    private(set) var appliedSnapshots: [FocusLiveActivitySnapshot?] = []
    private var results: [Bool]

    init(results: [Bool]) {
        self.results = results
    }

    func record(_ snapshot: FocusLiveActivitySnapshot?) -> Bool {
        appliedSnapshots.append(snapshot)
        if !results.isEmpty {
            return results.removeFirst()
        }
        return true
    }
}

@MainActor
@Suite("FocusLiveActivitySyncQueue")
struct FocusLiveActivitySyncQueueTests {
    private let baseDate = Date(timeIntervalSince1970: 1_765_171_200)

    private func makeFocusingSnapshot(sessionID: UUID = UUID()) -> FocusLiveActivitySnapshot {
        FocusLiveActivitySnapshot(
            sessionID: sessionID,
            taskTitle: "Focus Session",
            mode: .focusing,
            startedAt: baseDate,
            plannedEndAt: baseDate.addingTimeInterval(25 * 60),
            completedPomodoros: 0,
            estimatedPomodoros: 2
        )
    }

    @Test("Identical snapshot retries after apply fails and deduplicates once succeeded")
    func retriesSameSnapshotAfterFailure() async {
        let recorder = ApplyRecorder(results: [false, true, true])
        let queue = FocusLiveActivitySyncQueue { snapshot in
            await recorder.record(snapshot)
        }

        let snapshot = makeFocusingSnapshot()

        // First attempt fails (e.g. Live Activities disabled in Settings or request threw)
        queue.sync(snapshot)
        await queue.waitUntilIdle()

        // Retrying the exact same snapshot (e.g. scenePhase == .active) must NOT be dropped
        queue.sync(snapshot)
        await queue.waitUntilIdle()

        // Once applied successfully, another identical snapshot is deduplicated
        queue.sync(snapshot)
        await queue.waitUntilIdle()

        let recorded = await recorder.appliedSnapshots
        #expect(recorded.count == 2)
        #expect(recorded == [snapshot, snapshot])
    }

    @Test("Ending with nil snapshot clears active state and deduplicates repeated nil syncs")
    func endsAndDeduplicatesNilSnapshots() async {
        let recorder = ApplyRecorder(results: [true, true])
        let queue = FocusLiveActivitySyncQueue { snapshot in
            await recorder.record(snapshot)
        }

        let snapshot = makeFocusingSnapshot()

        queue.sync(snapshot)
        await queue.waitUntilIdle()

        queue.sync(nil)
        await queue.waitUntilIdle()

        queue.sync(nil)
        await queue.waitUntilIdle()

        let recorded = await recorder.appliedSnapshots
        #expect(recorded.count == 2)
        #expect(recorded[0] == snapshot)
        #expect(recorded[1] == nil)
    }
}
