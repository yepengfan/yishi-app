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
    /// A record in this snapshot that the person deleted a moment ago and can still put back.
    var deletionInUndo: TimerTarget?
    /// The same for a recorded session. Its own key, because an older version cannot read another kind of target.
    var sessionDeletionInUndo: UUID?
    /// The next occurrence that replaces the deleted one once that deletion is final.
    var successorInUndo: TaskItem?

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
        case deletionInUndo
        case sessionDeletionInUndo
        case successorInUndo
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
        self.deletionInUndo = try container.decodeIfPresent(TimerTarget.self, forKey: .deletionInUndo)
        self.sessionDeletionInUndo = try container.decodeIfPresent(UUID.self, forKey: .sessionDeletionInUndo)
        self.successorInUndo = try container.decodeIfPresent(TaskItem.self, forKey: .successorInUndo)
        if container.contains(.timer) {
            self.timer = (try? container.decode(Data.self, forKey: .timer)).flatMap {
                try? JSONDecoder().decode(StoredFocusTimer.self, from: $0)
            }
            if timer == nil { decoder.reportDroppedValue() }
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
        try container.encodeIfPresent(deletionInUndo, forKey: .deletionInUndo)
        try container.encodeIfPresent(sessionDeletionInUndo, forKey: .sessionDeletionInUndo)
        try container.encodeIfPresent(successorInUndo, forKey: .successorInUndo)
    }
}

/// Persistence contract for local-first timer storage.
public protocol FocusStoreProtocol: Sendable {
    var status: FocusStorageStatus { get }
    /// Tries again to open a file that could not be opened.
    func reopen()
    /// Moves a file that stays closed to a dated name, unread, and starts without it.
    func setAsideClosedFile()
    func acknowledgeRecovery()
    /// A snapshot whose save failed stays in the store and comes back here.
    func load() throws -> FocusStoreSnapshot?
    func save(_ snapshot: FocusStoreSnapshot) throws
    func reset() throws
}

public extension FocusStoreProtocol {
    var status: FocusStorageStatus { FocusStorageStatus() }
    func reopen() {}
    func setAsideClosedFile() {}
    func acknowledgeRecovery() {}
}

/// Atomic JSON store persisted under Application Support (or an explicit URL for tests).
public final class LocalFocusStore: FocusStoreProtocol, @unchecked Sendable {
    public let fileURL: URL
    private let lock = NSLock()
    private let clock: any FocusClock
    /// Opened on first use, so a store that is only asked for its URL never touches the file.
    private var opened: FocusStoreFile<LocalDocument>?

    public init(fileURL: URL? = nil, clock: any FocusClock = SystemFocusClock()) {
        self.clock = clock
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

    private func withFile<Result>(_ body: (inout FocusStoreFile<LocalDocument>) throws -> Result) rethrows -> Result {
        try lock.withLock {
            var file = opened ?? FocusStoreFile(url: fileURL, clock: clock)
            defer { opened = file }
            return try body(&file)
        }
    }

    public var status: FocusStorageStatus { withFile { $0.status } }

    public func reopen() {
        withFile { file in
            if !file.status.isReady { file.open() }
        }
    }

    public func setAsideClosedFile() { withFile { $0.setAsideClosedFile() } }

    public func acknowledgeRecovery() { withFile { $0.acknowledgeRecovery() } }

    public func load() throws -> FocusStoreSnapshot? { withFile { $0.document.isEmpty ? nil : $0.document.snapshot } }

    public func save(_ snapshot: FocusStoreSnapshot) throws {
        try withFile { file in
            var next = file.document
            next.snapshot = snapshot
            next.isEmpty = false
            try file.commit(next)
        }
    }

    public func reset() throws {
        try withFile { file in
            try file.delete()
        }
    }
}

private struct LocalDocument: FocusStoreDocument, Codable {
    private enum CodingKeys: String, CodingKey { case recovery }

    var snapshot: FocusStoreSnapshot
    var recovery: FocusStorageRecovery?
    /// True until there is something to load.
    var isEmpty = true

    init(snapshot: FocusStoreSnapshot) { self.snapshot = snapshot }

    init(from decoder: any Decoder) throws {
        snapshot = try FocusStoreSnapshot(from: decoder)
        recovery = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(FocusStorageRecovery.self, forKey: .recovery)
        isEmpty = false
    }

    func encode(to encoder: any Encoder) throws {
        try snapshot.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(recovery, forKey: .recovery)
    }

    init(decoding data: Data) throws {
        let read = try JSONDecoder.read(Self.self, from: data, dates: .iso8601)
        guard read.isComplete else { throw CocoaError(.coderReadCorrupt) }
        self = read.value
    }

    init(salvaging data: Data, at date: Date) {
        let salvage = FocusStoreSnapshot.salvage(DamagedJSON(data, keys: FocusStoreSnapshot.fileKeys))
        snapshot = salvage.content
        recovery = FocusStorageRecovery(date: date, damagedPlaces: salvage.damaged, unread: salvage.unread)
        isEmpty = false
    }

    mutating func restoreUnreadRecords() -> Int {
        guard let unread = recovery?.unread, !unread.isEmpty else { return 0 }
        let result = snapshot.restore(unread)
        recovery?.unread = result.unread
        return result.restored
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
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
