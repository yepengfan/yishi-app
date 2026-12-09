import Foundation
import Testing
@testable import YishiCore

@Suite("LocalFocusStore")
struct LocalFocusStoreTests {
    private func makeTempStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("yishi-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("nested", isDirectory: true)
            .appendingPathComponent("focus-store.json", isDirectory: false)
    }

    @Test("Round-trip save, load, and reset persist snapshot atomically")
    func roundTripPersistence() throws {
        let fileURL = makeTempStoreURL()
        defer {
            try? FileManager.default.removeItem(
                at: fileURL.deletingLastPathComponent().deletingLastPathComponent()
            )
        }

        let store = LocalFocusStore(fileURL: fileURL)
        #expect(try store.load() == nil)

        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let taskID = UUID()
        let task = TaskItem(
            id: taskID,
            title: "Ship Pomodoro v0",
            estimatedPomodoros: 3,
            isCompleted: false,
            createdAt: now
        )
        let session = FocusSession(
            taskID: taskID,
            taskTitle: task.title,
            startedAt: now.addingTimeInterval(-1800),
            endedAt: now.addingTimeInterval(-300),
            plannedSeconds: 1500,
            actualSeconds: 1500,
            outcome: .completed
        )
        let snapshot = FocusStoreSnapshot(
            tasks: [task],
            sessions: [session],
            selectedTaskID: taskID,
            selectedPresetMinutes: FocusPreset.deep.minutes
        )

        try store.save(snapshot)
        let loaded = try store.load()
        #expect(loaded == snapshot)

        try store.reset()
        #expect(try store.load() == nil)
    }

    @Test("Seed data provides realistic tasks and recent sessions inside the 6-hour ribbon")
    func seedDataIsValid() {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let seed = FocusSeedData.makeInitialSnapshot(now: now)

        #expect(!seed.tasks.isEmpty)
        #expect(seed.selectedTaskID != nil)
        #expect(seed.tasks.contains(where: { $0.id == seed.selectedTaskID }))

        let recentSessions = seed.sessions.filter {
            $0.endedAt > now.addingTimeInterval(-RollingFocusWindow.defaultDuration)
        }
        let segments = RollingFocusWindow.segments(
            from: seed.sessions,
            activeSession: nil,
            endingAt: now
        )
        #expect(segments.count == recentSessions.count)
        #expect(segments.contains(where: { $0.kind == .completed }))
        #expect(segments.contains(where: { $0.kind == .interrupted }))
        #expect(seed.queues.count == 8)
    }
}
