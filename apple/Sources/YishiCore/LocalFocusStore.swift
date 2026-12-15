import Foundation

/// Device-local timer state saved atomically with the completed session history.
enum StoredFocusTimer: Codable, Equatable, Sendable {
    case active(ActiveSessionContext, phase: PomodoroPhase, settings: FocusSettings)
    case rest(BreakContext, phase: PomodoroPhase)
}

/// Serializable snapshot of local tasks, budgeted queues, focus sessions, and user preferences.
public struct FocusStoreSnapshot: Codable, Sendable, Equatable {
    public var tasks: [TaskItem]
    public var queues: [BudgetedQueue]
    public var sessions: [FocusSession]
    public var selectedTaskID: UUID?
    public var selectedQueueID: UUID?
    public var selectedQueueItemID: UUID?
    public var selectedPresetMinutes: Int
    public var hiddenCalendarIDs: Set<String>
    var timer: StoredFocusTimer?

    public init(
        tasks: [TaskItem] = [],
        queues: [BudgetedQueue] = [],
        sessions: [FocusSession] = [],
        selectedTaskID: UUID? = nil,
        selectedQueueID: UUID? = nil,
        selectedQueueItemID: UUID? = nil,
        selectedPresetMinutes: Int = FocusPreset.classic.minutes,
        hiddenCalendarIDs: Set<String> = []
    ) {
        self.tasks = tasks
        self.queues = queues
        self.sessions = sessions
        self.selectedTaskID = selectedTaskID
        self.selectedQueueID = selectedQueueID
        self.selectedQueueItemID = selectedQueueItemID
        self.selectedPresetMinutes = selectedPresetMinutes
        self.hiddenCalendarIDs = hiddenCalendarIDs
    }

    private enum CodingKeys: String, CodingKey {
        case tasks
        case queues
        case sessions
        case selectedTaskID
        case selectedQueueID
        case selectedQueueItemID
        case selectedPresetMinutes
        case hiddenCalendarIDs
        case timer
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.tasks = try container.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        self.queues = try container.decodeIfPresent([BudgetedQueue].self, forKey: .queues) ?? []
        self.sessions = try container.decodeIfPresent([FocusSession].self, forKey: .sessions) ?? []
        self.selectedTaskID = try container.decodeIfPresent(UUID.self, forKey: .selectedTaskID)
        self.selectedQueueID = try container.decodeIfPresent(UUID.self, forKey: .selectedQueueID)
        self.selectedQueueItemID = try container.decodeIfPresent(UUID.self, forKey: .selectedQueueItemID)
        self.selectedPresetMinutes = try container.decodeIfPresent(Int.self, forKey: .selectedPresetMinutes)
            ?? FocusPreset.classic.minutes
        let decodedHidden = try container.decodeIfPresent([String].self, forKey: .hiddenCalendarIDs) ?? []
        self.hiddenCalendarIDs = Set(decodedHidden)
        if let data = try? container.decodeIfPresent(Data.self, forKey: .timer) {
            self.timer = try? JSONDecoder().decode(StoredFocusTimer.self, from: data)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(tasks, forKey: .tasks)
        try container.encode(queues, forKey: .queues)
        try container.encode(sessions, forKey: .sessions)
        try container.encodeIfPresent(selectedTaskID, forKey: .selectedTaskID)
        try container.encodeIfPresent(selectedQueueID, forKey: .selectedQueueID)
        try container.encodeIfPresent(selectedQueueItemID, forKey: .selectedQueueItemID)
        try container.encode(selectedPresetMinutes, forKey: .selectedPresetMinutes)
        try container.encode(hiddenCalendarIDs.sorted(), forKey: .hiddenCalendarIDs)
        // Timer deadlines retain subsecond precision independently of the history date format.
        if let timer { try container.encode(JSONEncoder().encode(timer), forKey: .timer) }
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
