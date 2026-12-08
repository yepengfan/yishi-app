import Foundation

/// Serializable snapshot of local tasks, focus sessions, and user preferences.
public struct FocusStoreSnapshot: Codable, Sendable, Equatable {
    public var tasks: [TaskItem]
    public var sessions: [FocusSession]
    public var selectedTaskID: UUID?
    public var selectedPresetMinutes: Int

    public init(
        tasks: [TaskItem] = [],
        sessions: [FocusSession] = [],
        selectedTaskID: UUID? = nil,
        selectedPresetMinutes: Int = FocusPreset.classic.minutes
    ) {
        self.tasks = tasks
        self.sessions = sessions
        self.selectedTaskID = selectedTaskID
        self.selectedPresetMinutes = selectedPresetMinutes
    }
}

/// Persistence contract for local-first Pomodoro storage.
public protocol FocusStoreProtocol: Sendable {
    func load() throws -> FocusStoreSnapshot?
    func save(_ snapshot: FocusStoreSnapshot) throws
    func reset() throws
}

/// Atomic JSON store persisted under Application Support (or an explicit URL for tests).
public final class LocalFocusStore: FocusStoreProtocol, Sendable {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.fileURL = appSupport
                .appendingPathComponent("Yishi", isDirectory: true)
                .appendingPathComponent("focus-store.json", isDirectory: false)
        }
    }

    public func load() throws -> FocusStoreSnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL)
        return try Self.makeDecoder().decode(FocusStoreSnapshot.self, from: data)
    }

    public func save(_ snapshot: FocusStoreSnapshot) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let data = try Self.makeEncoder().encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }

    public func reset() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Ephemeral store for previews, snapshots, and isolated unit tests.
public final class InMemoryFocusStore: FocusStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: FocusStoreSnapshot?

    public init(initialSnapshot: FocusStoreSnapshot? = nil) {
        self.snapshot = initialSnapshot
    }

    public func load() throws -> FocusStoreSnapshot? {
        lock.withLock { snapshot }
    }

    public func save(_ snapshot: FocusStoreSnapshot) throws {
        lock.withLock { self.snapshot = snapshot }
    }

    public func reset() throws {
        lock.withLock { self.snapshot = nil }
    }
}

/// First-launch seed data so the 6-hour ribbon and task picker are immediately tangible.
public enum FocusSeedData {
    private static let primaryTaskID = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
    private static let secondTaskID = UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID()
    private static let thirdTaskID = UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID()

    public static func makeInitialSnapshot(now: Date) -> FocusStoreSnapshot {
        FocusStoreSnapshot(
            tasks: makeSeedTasks(now: now),
            sessions: makeSeedSessions(now: now),
            selectedTaskID: primaryTaskID,
            selectedPresetMinutes: FocusPreset.classic.minutes
        )
    }

    private static func makeSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: primaryTaskID,
                title: "Design Pomodoro vertical slice",
                estimatedPomodoros: 4,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-6 * 3600)
            ),
            TaskItem(
                id: secondTaskID,
                title: "Review offline sync contract",
                estimatedPomodoros: 2,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-5 * 3600)
            ),
            TaskItem(
                id: thirdTaskID,
                title: "Prepare Phase 1 task schema",
                estimatedPomodoros: 3,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-4 * 3600)
            )
        ]
    }

    private static func makeSeedSessions(now: Date) -> [FocusSession] {
        [
            FocusSession(
                id: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa") ?? UUID(),
                taskID: secondTaskID,
                taskTitle: "Review offline sync contract",
                startedAt: now.addingTimeInterval(-4.8 * 3600),
                endedAt: now.addingTimeInterval(-4.8 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb") ?? UUID(),
                taskID: primaryTaskID,
                taskTitle: "Design Pomodoro vertical slice",
                startedAt: now.addingTimeInterval(-3.4 * 3600),
                endedAt: now.addingTimeInterval(-3.4 * 3600 + 14 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 14 * 60,
                outcome: .interrupted
            ),
            FocusSession(
                id: UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccccc") ?? UUID(),
                taskID: primaryTaskID,
                taskTitle: "Design Pomodoro vertical slice",
                startedAt: now.addingTimeInterval(-2.2 * 3600),
                endedAt: now.addingTimeInterval(-2.2 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "dddddddd-dddd-dddd-dddd-dddddddddddd") ?? UUID(),
                taskID: primaryTaskID,
                taskTitle: "Design Pomodoro vertical slice",
                startedAt: now.addingTimeInterval(-1.1 * 3600),
                endedAt: now.addingTimeInterval(-1.1 * 3600 + 28 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 28 * 60,
                outcome: .completed
            )
        ]
    }
}
