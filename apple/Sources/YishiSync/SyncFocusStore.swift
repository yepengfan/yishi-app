import CloudKit
import Foundation
import os
import YishiCore

/// The local snapshot and outbox share one atomic write. The top-level snapshot remains
/// readable by LocalFocusStore so existing installations can be upgraded in place.
final class SyncFocusStore: FocusStoreProtocol, @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "CloudSync")
    private let clock: any FocusClock
    private let lock = NSLock()
    private var file: FocusStoreFile<SyncDocument>
    private var didWriteChanges: (@Sendable () -> Void)?
    private var document: SyncDocument { file.document }

    /// `legacy` is the older location of the file, read once when there is no file at `fileURL` yet.
    init(fileURL: URL, legacy: LocalFocusStore? = nil, clock: any FocusClock = SystemFocusClock()) {
        self.clock = clock
        file = FocusStoreFile(url: fileURL, importing: legacy?.fileURL, clock: clock)
    }

    var status: FocusStorageStatus { lock.withLock { file.status } }

    func reopen() {
        lock.withLock { if !file.status.isReady { file.open() } }
    }

    func setAsideClosedFile() { lock.withLock { file.setAsideClosedFile() } }

    func acknowledgeRecovery() { lock.withLock { file.acknowledgeRecovery() } }

    func observeLocalChanges(_ callback: @escaping @Sendable () -> Void) {
        lock.withLock { didWriteChanges = callback }
    }

    func load() -> FocusStoreSnapshot? {
        lock.withLock { document.snapshot }
    }

    func save(_ snapshot: FocusStoreSnapshot) throws {
        let callback = try lock.withLock {
            var next = document
            next.replica.capture(old: next.snapshot, new: snapshot, now: clock.now())
            next.snapshot = snapshot
            let changed = next.replica.pending != document.replica.pending
            // A change that cannot be written stays in memory, so the next write or fetched record includes it.
            try file.commit(next)
            return changed ? didWriteChanges : nil
        }
        callback?()
    }

    func reset() throws {
        try save(FocusStoreSnapshot())
    }

    var pending: [SyncEntity] { lock.withLock { document.replica.pending } }

    /// True once this data belongs to an iCloud account.
    var isBound: Bool { lock.withLock { document.account != nil } }

    func bind(to account: String) throws -> Bool {
        try lock.withLock {
            if let bound = document.account { return bound == account }
            var next = document
            next.account = account
            try commit(next)
            if file.status.recoveredThisLaunch {
                Self.logger.notice("The damaged file had no readable account name, so it now belongs to the active account")
            }
            return true
        }
    }

    var state: CKSyncEngine.State.Serialization? { lock.withLock { document.state } }
    var catchUpCursor: CloudCatchUpCursor { lock.withLock { document.catchUpCursor ?? CloudCatchUpCursor() } }

    func saveState(_ state: CKSyncEngine.State.Serialization) throws {
        try lock.withLock {
            var next = document
            next.state = state
            try commit(next)
        }
    }

    /// Returns true when the live domain model needs reloading.
    func receive(
        _ entities: [SyncEntity], deletions: [RecordKey] = [], acknowledgementsOnly: Bool = false,
        catchUpCursor: CloudCatchUpCursor? = nil
    ) throws -> Bool {
        return try lock.withLock {
            if entities.isEmpty && deletions.isEmpty
                && (catchUpCursor == nil || catchUpCursor == document.catchUpCursor) { return false }
            var next = document
            for entity in entities {
                if acknowledgementsOnly {
                    next.replica.acknowledge(entity)
                } else {
                    next.replica.receive(entity)
                }
            }
            for deletion in deletions { next.replica.receiveDeletion(deletion) }
            next.snapshot = next.replica.project(onto: document.snapshot)
            if let catchUpCursor { next.catchUpCursor = catchUpCursor }
            let changed = next.snapshot != document.snapshot
            try commit(next)
            return changed
        }
    }

    /// Returns whether CloudKit needs a replacement zone populated from the local data.
    func applyZoneDeletion(_ reason: CKDatabase.DatabaseChange.Deletion.Reason) throws -> Bool {
        try lock.withLock {
            var next = document
            let recover = reason == .encryptedDataReset
            if recover {
                next.replica.requeueAll()
                next.catchUpCursor = nil
            } else {
                next = SyncDocument(
                    snapshot: FocusStoreSnapshot(
                        selectedPresetMinutes: document.snapshot.selectedPresetMinutes,
                        hiddenCalendarIDs: document.snapshot.hiddenCalendarIDs
                    )
                )
                next.account = document.account
                next.state = document.state
            }
            try commit(next)
            if !recover {
                // Clearing the iCloud data clears this device too, so no copy of it may stay behind.
                do {
                    try file.deleteCopies()
                } catch {
                    Self.logger.error("Dated copies could not be deleted (code \((error as NSError).code))")
                }
            }
            return recover
        }
    }

    /// Sync data that cannot be written is dropped, so it is fetched again from the last saved position.
    private func commit(_ next: SyncDocument) throws { try file.commit(next, keepsOnFailure: false) }
}
