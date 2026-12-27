import Foundation
import Testing
@testable import YishiCore
@testable import YishiLiveActivity

@MainActor
@Suite("FocusLiveActivitySyncQueue")
struct FocusLiveActivitySyncQueueTests {
    @Test("An unchanged snapshot is applied again, because its activity may be gone")
    func appliesAnUnchangedSnapshotAgain() async {
        let recorder = ApplyRecorder()
        let queue = FocusLiveActivitySyncQueue { await recorder.record($0) }
        let snapshot = makeSnapshot()

        for value in [snapshot, snapshot, nil, nil] {
            queue.sync(value)
            await queue.waitUntilIdle()
        }

        #expect(await recorder.appliedSnapshots == [snapshot, snapshot, nil, nil])
    }

    @Test("Snapshots that arrive during an update run one at a time and only the latest is applied")
    func coalescesToTheLatestSnapshot() async {
        let recorder = ApplyRecorder(holdsFirst: true)
        let queue = FocusLiveActivitySyncQueue { await recorder.record($0) }
        let first = makeSnapshot(), skipped = makeSnapshot(), latest = makeSnapshot()

        queue.sync(first)
        await recorder.waitUntilHolding()
        queue.sync(skipped)
        queue.sync(latest)
        await recorder.release()
        await queue.waitUntilIdle()

        #expect(await recorder.appliedSnapshots == [first, latest])
    }
}

@MainActor
@Suite("FocusActivityRecord")
struct FocusActivityRecordTests {
    private let requestedAt = Date(timeIntervalSince1970: 1_765_171_200)

    private func record(_ snapshot: FocusLiveActivitySnapshot, isDismissed: Bool = false) -> FocusActivityRecord {
        FocusActivityRecord(
            activityID: "activity", requestedAt: requestedAt, snapshot: snapshot, isDismissed: isDismissed
        )
    }

    @Test(
        "What the person removed stays hidden for an unchanged timer",
        arguments: [FocusLiveActivitySnapshot.Mode.focusing, .paused, .overrun, .breakTime, .breakOver]
    )
    func dismissedTimerStaysHidden(mode: FocusLiveActivitySnapshot.Mode) {
        let snapshot = makeSnapshot(mode: mode)
        var record = record(snapshot)
        #expect(!record.keepsHidden(snapshot))
        record.noteRemoval(at: requestedAt.addingTimeInterval(60), couldBeDismissed: true)
        #expect(record.keepsHidden(snapshot))
    }

    @Test(
        "What the system removed shows again: in a new process and after eight hours",
        arguments: [(60.0, false), (28_800.0, true)]
    )
    func systemRemovalShowsAgain(elapsed: TimeInterval, couldBeDismissed: Bool) {
        let snapshot = makeSnapshot()
        var removed = record(snapshot), dismissed = record(snapshot, isDismissed: true)
        removed.noteRemoval(at: requestedAt.addingTimeInterval(elapsed), couldBeDismissed: couldBeDismissed)
        dismissed.noteRemoval(at: requestedAt.addingTimeInterval(elapsed), couldBeDismissed: couldBeDismissed)
        #expect(!removed.keepsHidden(snapshot))
        #expect(dismissed.keepsHidden(snapshot), "An earlier dismissal still counts")
    }

    @Test("A new task title does not bring back what the person dismissed")
    func renamedTaskStaysHidden() {
        let snapshot = makeSnapshot()
        let renamed = makeSnapshot(sessionID: snapshot.sessionID, title: "New title")
        #expect(record(snapshot, isDismissed: true).keepsHidden(renamed))
    }

    @Test("A changed or new timer shows again")
    func changedTimerShowsAgain() {
        let snapshot = makeSnapshot()
        let paused = makeSnapshot(sessionID: snapshot.sessionID, mode: .paused)
        let resumed = makeSnapshot(sessionID: snapshot.sessionID, startedAt: snapshot.startedAt.addingTimeInterval(5))
        for next in [paused, resumed, makeSnapshot()] {
            #expect(!record(snapshot, isDismissed: true).keepsHidden(next))
        }
    }

    @Test("The record survives a relaunch unchanged")
    func recordSurvivesRelaunch() throws {
        let suite = "FocusActivityRecordTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let saved = record(makeSnapshot(startedAt: requestedAt.addingTimeInterval(0.123_456_7)), isDismissed: true)

        FocusActivityRecordStore(defaults: defaults).record = saved
        #expect(FocusActivityRecordStore(defaults: defaults).record == saved)

        FocusActivityRecordStore(defaults: defaults).record = nil
        #expect(FocusActivityRecordStore(defaults: defaults).record == nil)
    }

    @Test("A record written without the dot order still keeps its timer hidden")
    func recordWithoutTheDotOrder() throws {
        let saved = record(makeSnapshot(finished: [.partial(actualSeconds: 750)]), isDismissed: true)
        let json = try #require(String(bytes: JSONEncoder().encode(saved), encoding: .utf8))
        let older = json.replacingOccurrences(of: "\"completedBefore\"", with: "\"unknown\"")

        let restored = try JSONDecoder().decode(FocusActivityRecord.self, from: Data(older.utf8))
        #expect(restored.snapshot.partialEffort?.completedBefore == nil)
        #expect(restored.keepsHidden(saved.snapshot))
    }
}

private func makeSnapshot(
    sessionID: UUID = UUID(), title: String = "Focus Session", mode: FocusLiveActivitySnapshot.Mode = .focusing,
    startedAt: Date = Date(timeIntervalSince1970: 1_765_171_200), finished: [EffortPip.Kind] = []
) -> FocusLiveActivitySnapshot {
    FocusLiveActivitySnapshot(
        sessionID: sessionID, taskTitle: title, mode: mode, startedAt: startedAt,
        plannedEndAt: startedAt.addingTimeInterval(25 * 60), completedPomodoros: 0,
        partialEffort: .init(finished: finished), estimatedPomodoros: 2
    )
}

private actor ApplyRecorder {
    private(set) var appliedSnapshots: [FocusLiveActivitySnapshot?] = []
    private var holdsFirst: Bool
    private var held: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?

    init(holdsFirst: Bool = false) {
        self.holdsFirst = holdsFirst
    }

    func record(_ snapshot: FocusLiveActivitySnapshot?) async {
        appliedSnapshots.append(snapshot)
        guard holdsFirst else { return }
        holdsFirst = false
        await withCheckedContinuation {
            held = $0
            observer?.resume()
            observer = nil
        }
    }

    func waitUntilHolding() async {
        if held == nil { await withCheckedContinuation { observer = $0 } }
    }

    func release() {
        held?.resume()
        held = nil
    }
}
