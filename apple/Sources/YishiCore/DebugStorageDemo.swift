#if DEBUG
import Foundation

/// Shows the messages about the data file without a real failure. Used by demo launches and UI tests.
public final class DebugStorageStore: FocusStoreProtocol, @unchecked Sendable {
    public enum Demo: String, Sendable {
        case saveFailed = "save-failed", diskFull = "disk-full", damaged, newerVersion = "newer-version"
    }

    private let lock = NSLock()
    private var snapshot: FocusStoreSnapshot
    private var current = FocusStorageStatus()

    public init(_ demo: Demo, snapshot: FocusStoreSnapshot) {
        self.snapshot = snapshot
        let now = Date()
        switch demo {
        case .saveFailed: current.saveFailure = FocusStorageFailure(CocoaError(.fileWriteNoPermission), at: now)
        case .diskFull: current.saveFailure = FocusStorageFailure(CocoaError(.fileWriteOutOfSpace), at: now)
        case .damaged: current.recovery = FocusStorageRecovery(date: now, copyName: "copy", damagedPlaces: 1)
        case .newerVersion:
            current.recovery = FocusStorageRecovery(
                date: now, copyName: "copy", unread: [UnreadRecord(.queues, position: 0, json: Data())]
            )
        }
    }

    public var status: FocusStorageStatus { lock.withLock { current } }

    public func acknowledgeRecovery() { lock.withLock { current.recovery?.isAcknowledged = true } }

    public func load() -> FocusStoreSnapshot? { lock.withLock { snapshot } }

    public func save(_ snapshot: FocusStoreSnapshot) throws {
        try lock.withLock {
            self.snapshot = snapshot
            if current.saveFailure != nil { throw CocoaError(.fileWriteUnknown) }
        }
    }

    public func reset() {}
}

public extension SyncMonitor {
    /// A monitor in one of the states that Settings shows.
    static func demo(_ name: String) -> SyncMonitor {
        let defaults = UserDefaults(suiteName: "SyncMonitorDemo") ?? .standard
        defaults.removePersistentDomain(forName: "SyncMonitorDemo")
        let monitor = SyncMonitor(defaults: defaults)
        monitor.accountFound(isSame: name != "other-account")
        monitor.fetched()
        switch name {
        case "syncing": monitor.pendingChanged(true)
        case "offline": monitor.networkChanged(isOnline: false)
        case "restoring": monitor.began(isRestoring: true)
        case "signed-out": monitor.requestFailed(.signedOut)
        case "storage-full": monitor.changeFailed("demo", .storageFull)
        case "failing": for _ in 0..<3 { monitor.changeFailed("demo", .lasting) }
        default: break
        }
        return monitor
    }
}
#endif
