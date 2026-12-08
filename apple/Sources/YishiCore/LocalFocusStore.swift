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

/// First-launch seed data so the 2D planning radar, 6-hour ribbon, and task picker are immediately tangible.
public enum FocusSeedData {
    private static let q1TaskID = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
    private static let q2EvalTaskID = UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID()
    private static let q2ReadingTaskID = UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID()
    private static let q2PolishTaskID = UUID(uuidString: "44444444-4444-4444-4444-444444444444") ?? UUID()
    private static let q2CdkTaskID = UUID(uuidString: "55555555-5555-5555-5555-555555555555") ?? UUID()
    private static let q3InvoiceTaskID = UUID(uuidString: "66666666-6666-6666-6666-666666666666") ?? UUID()
    private static let q3DomainTaskID = UUID(uuidString: "77777777-7777-7777-7777-777777777777") ?? UUID()
    private static let q4SnapStartTaskID = UUID(uuidString: "88888888-8888-8888-8888-888888888888") ?? UUID()
    private static let q4CleanupTaskID = UUID(uuidString: "99999999-9999-9999-9999-999999999999") ?? UUID()

    public static func makeInitialSnapshot(now: Date) -> FocusStoreSnapshot {
        FocusStoreSnapshot(
            tasks: makeSeedTasks(now: now),
            sessions: makeSeedSessions(now: now),
            selectedTaskID: q1TaskID,
            selectedPresetMinutes: FocusPreset.classic.minutes
        )
    }

    private static func makeSeedTasks(now: Date) -> [TaskItem] {
        makeImportantSeedTasks(now: now) + makeNormalSeedTasks(now: now)
    }

    private static func makeImportantSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: q1TaskID,
                title: "DynamoDB 单表建模定稿",
                estimatedPomodoros: 6,
                importanceScore: 0.86,
                deadline: now.addingTimeInterval(13 * 3600),
                userOverrideMinutes: 165,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-6 * 3600)
            ),
            TaskItem(
                id: q2EvalTaskID,
                title: "编写 AI 估时离线评测脚本",
                estimatedPomodoros: 6,
                importanceScore: 0.80,
                deadline: now.addingTimeInterval(46 * 3600),
                userOverrideMinutes: 150,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-5 * 3600)
            ),
            TaskItem(
                id: q2ReadingTaskID,
                title: "精读 DDIA 第七章事务隔离",
                estimatedPomodoros: 2,
                importanceScore: 0.72,
                deadline: nil,
                userOverrideMinutes: 50,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-4.5 * 3600)
            ),
            TaskItem(
                id: q2PolishTaskID,
                title: "检查 iOS 27 Liquid Glass 动效细节",
                estimatedPomodoros: 1,
                importanceScore: 0.62,
                deadline: now.addingTimeInterval(72 * 3600),
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-4 * 3600)
            ),
            TaskItem(
                id: q2CdkTaskID,
                title: "整理下一版 CDK 部署权限清单",
                estimatedPomodoros: 3,
                importanceScore: 0.56,
                deadline: now.addingTimeInterval(156 * 3600),
                userOverrideMinutes: 75,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-3.5 * 3600)
            )
        ]
    }

    private static func makeNormalSeedTasks(now: Date) -> [TaskItem] {
        [
            TaskItem(
                id: q3InvoiceTaskID,
                title: "确认报销发票并提交审批",
                estimatedPomodoros: 1,
                importanceScore: 0.28,
                deadline: now.addingTimeInterval(2.5 * 3600),
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-3 * 3600)
            ),
            TaskItem(
                id: q3DomainTaskID,
                title: "续费域名与检查 SSL 自动续期",
                estimatedPomodoros: 1,
                importanceScore: 0.17,
                deadline: now.addingTimeInterval(4.5 * 3600),
                userOverrideMinutes: 20,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-2.5 * 3600)
            ),
            TaskItem(
                id: q4SnapStartTaskID,
                title: "调研 Lambda SnapStart 冷启动数据",
                estimatedPomodoros: 2,
                importanceScore: 0.27,
                deadline: now.addingTimeInterval(96 * 3600),
                userOverrideMinutes: 50,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-2 * 3600)
            ),
            TaskItem(
                id: q4CleanupTaskID,
                title: "清理桌面与下载目录归档",
                estimatedPomodoros: 1,
                importanceScore: 0.15,
                deadline: nil,
                userOverrideMinutes: 25,
                isCompleted: false,
                createdAt: now.addingTimeInterval(-1.5 * 3600)
            )
        ]
    }

    private static func makeSeedSessions(now: Date) -> [FocusSession] {
        [
            FocusSession(
                id: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa") ?? UUID(),
                taskID: q2EvalTaskID,
                taskTitle: "编写 AI 估时离线评测脚本",
                startedAt: now.addingTimeInterval(-4.8 * 3600),
                endedAt: now.addingTimeInterval(-4.8 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: "DynamoDB 单表建模定稿",
                startedAt: now.addingTimeInterval(-3.4 * 3600),
                endedAt: now.addingTimeInterval(-3.4 * 3600 + 14 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 14 * 60,
                outcome: .interrupted
            ),
            FocusSession(
                id: UUID(uuidString: "cccccccc-cccc-cccc-cccc-cccccccccccc") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: "DynamoDB 单表建模定稿",
                startedAt: now.addingTimeInterval(-2.2 * 3600),
                endedAt: now.addingTimeInterval(-2.2 * 3600 + 25 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 25 * 60,
                outcome: .completed
            ),
            FocusSession(
                id: UUID(uuidString: "dddddddd-dddd-dddd-dddd-dddddddddddd") ?? UUID(),
                taskID: q1TaskID,
                taskTitle: "DynamoDB 单表建模定稿",
                startedAt: now.addingTimeInterval(-1.1 * 3600),
                endedAt: now.addingTimeInterval(-1.1 * 3600 + 28 * 60),
                plannedSeconds: 25 * 60,
                actualSeconds: 28 * 60,
                outcome: .completed
            )
        ]
    }
}
