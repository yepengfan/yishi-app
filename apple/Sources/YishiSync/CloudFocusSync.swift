import CloudKit
import Foundation
import Network
import os
import YishiCore

@MainActor
public final class CloudFocusSync: CKSyncEngineDelegate {
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "CloudSync")
    private let store: SyncFocusStore
    private let container: CKContainer
    private let zone = CKRecordZone.ID(zoneName: "Yishi")
    private let transportEnabled: Bool
    private let reachability = NWPathMonitor()
    private var accountObserver: (any NSObjectProtocol)?
    private var engine: CKSyncEngine?
    private var activeAccount: String?
    private var refreshing = false
    private var accountGeneration = 0
    private var retry: Task<Void, Never>?
    private var catchUpTask: Task<Void, Never>?
    private var zoneGeneration = 0
    private var deferredRecords: Set<CKRecord.ID> = []
    public let focus: PomodoroEngine
    public let monitor = SyncMonitor()

    public static func connect(bundle: Bundle = .main) -> CloudFocusSync? {
        guard let identifier = bundle.object(forInfoDictionaryKey: "YishiCloudKitContainer") as? String,
              identifier.hasPrefix("iCloud.") else { return nil }
        // A file that cannot be opened or read is the store's to handle. A second store on it could replace it.
        let store = SyncFocusStore(fileURL: localStore(bundle: bundle).fileURL, legacy: legacyMacStore(bundle: bundle))
        return CloudFocusSync(identifier: identifier, store: store, transportEnabled: transportEnabled(bundle: bundle))
    }

    private static func transportEnabled(bundle: Bundle) -> Bool {
        #if DEBUG
        if bundle.bundleIdentifier == "com.yepengfan.yishi.dev" {
            return !ProcessInfo.processInfo.arguments.contains("--pause-cloud-sync")
        }
        #endif
        return true
    }

    public static func localStore(bundle: Bundle = .main) -> LocalFocusStore {
        let local = LocalFocusStore()
        #if os(macOS)
        if bundle.bundleIdentifier == "com.yepengfan.yishi.dev" {
            return LocalFocusStore(
                fileURL: local.fileURL.deletingLastPathComponent().appendingPathComponent("focus-store-dev.json")
            )
        }
        #endif
        return local
    }

    private static func legacyMacStore(bundle: Bundle) -> LocalFocusStore? {
        #if os(macOS)
        // App Sandbox relocates Application Support. Import only the production app's legacy path.
        guard bundle.bundleIdentifier == "com.yepengfan.yishi" else { return nil }
        let home = FileManager.default.homeDirectory(forUser: NSUserName())
        guard let home else { return nil }
        let legacy = home.appendingPathComponent("Library/Application Support/Yishi/focus-store.json")
        return legacy == localStore(bundle: bundle).fileURL ? nil : LocalFocusStore(fileURL: legacy)
        #else
        return nil
        #endif
    }

    private init(identifier: String, store: SyncFocusStore, transportEnabled: Bool) {
        container = CKContainer(identifier: identifier)
        self.store = store
        self.transportEnabled = transportEnabled
        focus = PomodoroEngine(store: store)
        guard transportEnabled else { return }
        store.observeLocalChanges { [weak self] in
            Task { @MainActor in self?.enqueuePending() }
        }
        reachability.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in
                self?.monitor.networkChanged(isOnline: isOnline)
                if isOnline { await self?.refresh() }
            }
        }
        reachability.start(queue: DispatchQueue(label: "com.yepengfan.yishi.CloudSync"))
        accountObserver = NotificationCenter.default.addObserver(
            forName: .CKAccountChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.accountChanged() }
        }
    }

    isolated deinit {
        reachability.cancel()
        retry?.cancel()
        catchUpTask?.cancel()
        if let accountObserver { NotificationCenter.default.removeObserver(accountObserver) }
    }

    public func refresh() async {
        guard focus.openStorage() else {
            Self.logger.notice("Sync waits for the data file")
            return
        }
        guard transportEnabled, !refreshing else { return }
        refreshing = true
        let generation = accountGeneration
        // Without a position every record is fetched again, which also brings back what a damaged file lost.
        monitor.began(isRestoring: store.status.recovery != nil && store.state == nil)
        defer {
            refreshing = false
            monitor.ended()
            monitor.pendingChanged(!store.pending.isEmpty)
            if generation != accountGeneration {
                Task { await refresh() }
            }
        }
        do {
            let user = try await container.userRecordID()
            guard generation == accountGeneration else { return }
            let isSameAccount = try store.bind(to: user.recordName)
            monitor.accountFound(isSame: isSameAccount)
            guard isSameAccount else {
                Self.logger.notice("Sync is paused because the active iCloud account differs from the local account")
                return
            }
            activeAccount = user.recordName
            deferredRecords.removeAll()
            let sync = engine ?? startEngine()
            enqueuePending()
            try await sync.fetchChanges()
            guard sync === engine else { return }
            monitor.fetched()
            guard !store.pending.isEmpty else { return }
            try await sync.sendChanges()
        } catch {
            let code = (error as NSError).code
            let isFromICloud = error is CKError && store.isBound || error is URLError
            let failure = SyncFailure(error)
            // Without an account of its own, or with a local error, the data has nothing that sync could stop.
            monitor.requestFailed(failure == .lasting && !isFromICloud ? .temporary : failure)
            Self.logger.debug("Sync refresh deferred (code \(code)): \(error.localizedDescription, privacy: .private)")
        }
    }

    public func receiveRemoteNotification(_ payload: [String: Any]) {
        guard transportEnabled,
              let notification = CKNotification(fromRemoteNotificationDictionary: payload) as? CKDatabaseNotification,
              notification.databaseScope == .private,
              notification.containerIdentifier == container.containerIdentifier else { return }
        // CKSyncEngine listens for CloudKit pushes itself. Use its public fetch path
        // when the hosting application receives the same notification.
        Self.logger.debug("Received private CloudKit database notification")
        Task { await refresh() }
    }

    private func startEngine() -> CKSyncEngine {
        let state = store.state
        let config = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase, stateSerialization: state, delegate: self
        )
        let sync = CKSyncEngine(config)
        engine = sync
        if state == nil { sync.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zone))]) }
        startCatchUp()
        Self.logger.info("Sync engine started for \(self.container.containerIdentifier ?? "", privacy: .public)")
        return sync
    }

    private func accountChanged() {
        accountGeneration += 1
        let previous = engine
        engine = nil
        activeAccount = nil
        Task {
            await previous?.cancelOperations()
            await refresh()
        }
    }

    private func enqueuePending() {
        let pending = store.pending
        monitor.pendingChanged(!pending.isEmpty)
        guard let engine else { return }
        let changes = pending.map { CKSyncEngine.PendingRecordZoneChange.saveRecord(recordID($0.key)) }
        let queued = Set(engine.state.pendingRecordZoneChanges)
        let missing = changes.filter { !queued.contains($0) }
        if !missing.isEmpty { engine.state.add(pendingRecordZoneChanges: missing) }
    }

    private func recordID(_ key: RecordKey) -> CKRecord.ID {
        CKRecord.ID(recordName: key.name, zoneID: zone)
    }

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard engine === syncEngine else { return }
        do {
            switch event {
            case .stateUpdate(let update):
                try store.saveState(update.stateSerialization)
            case .accountChange(let change):
                handleAccountChange(change)
            case .fetchedRecordZoneChanges(let changes):
                try handleFetched(changes)
            case .sentRecordZoneChanges(let changes):
                try handleSent(changes, engine: syncEngine)
            case .fetchedDatabaseChanges(let changes):
                try handleDatabaseChanges(changes, engine: syncEngine)
            case .sentDatabaseChanges(let changes):
                changes.failedZoneSaves.forEach { save in
                    monitor.changeFailed(save.zone.zoneID.zoneName, SyncFailure(save.error))
                    Self.logger.error("Zone save failed with CloudKit code \(save.error.errorCode)")
                }
            default:
                break
            }
        } catch {
            suspendAfterStoreError(error)
        }
    }

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) {
        if case .signIn(let user) = change.changeType, user.recordName == activeAccount { return }
        accountChanged()
    }

    private func handleDatabaseChanges(
        _ changes: CKSyncEngine.Event.FetchedDatabaseChanges, engine: CKSyncEngine
    ) throws {
        guard let deletion = changes.deletions.first(where: { $0.zoneID == zone }) else { return }
        try handleZoneDeletion(deletion.reason, engine: engine)
    }

    private func handleZoneDeletion(_ reason: CKDatabase.DatabaseChange.Deletion.Reason, engine: CKSyncEngine) throws {
        if try store.applyZoneDeletion(reason) {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zone))])
            enqueuePending()
        } else {
            engine.state.remove(pendingRecordZoneChanges: engine.state.pendingRecordZoneChanges)
            engine.state.remove(pendingDatabaseChanges: engine.state.pendingDatabaseChanges)
            try focus.reloadStoredEntities()
        }
        zoneGeneration += 1
    }

    private func handleFetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) throws {
        let removed = changes.deletions.filter { $0.recordID.zoneID == zone }
            .compactMap { RecordKey(name: $0.recordID.recordName) }
        try receive(changes.modifications.map(\.record), deletions: removed)
        enqueuePending()
        Self.logger.info("Fetched \(changes.modifications.count) changed and \(removed.count) removed records")
    }

    private func handleSent(_ changes: CKSyncEngine.Event.SentRecordZoneChanges, engine: CKSyncEngine) throws {
        var records = changes.savedRecords
        let pendingIDs = Set(store.pending.map { recordID($0.key) })
        for failure in changes.failedRecordSaves where pendingIDs.contains(failure.record.recordID) {
            if let server = failure.error.serverRecord {
                records.append(server)
            } else if failure.error.code == .zoneNotFound {
                engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zone))])
                engine.state.add(pendingRecordZoneChanges: [.saveRecord(failure.record.recordID)])
            } else {
                deferredRecords.insert(failure.record.recordID)
                monitor.changeFailed(failure.record.recordID.recordName, SyncFailure(failure.error))
                scheduleRetry(after: failure.error.retryAfterSeconds ?? 60)
            }
            Self.logger.notice("Record save failed with CloudKit code \(failure.error.errorCode)")
        }
        try receive(records, acknowledgementsOnly: true)
        monitor.changesSaved(changes.savedRecords.map(\.recordID.recordName))
        // A new local mutation may have replaced the revision that just finished sending.
        enqueuePending()
        Self.logger.info("Saved \(changes.savedRecords.count) records")
    }

    private func receive(
        _ records: [CKRecord], deletions: [RecordKey] = [], acknowledgementsOnly: Bool = false,
        catchUpCursor: CloudCatchUpCursor? = nil
    ) throws {
        let entities = records.filter { $0.recordID.zoneID == zone }.compactMap { record in
            guard RecordKind(rawValue: record.recordType) != nil else { return nil as SyncEntity? }
            do {
                return try CloudRecordMapper.entity(from: record)
            } catch {
                Self.logger.error("Unable to decode record type \(record.recordType, privacy: .public)")
                return nil
            }
        }
        if try store.receive(
            entities, deletions: deletions, acknowledgementsOnly: acknowledgementsOnly, catchUpCursor: catchUpCursor
        ) {
            try focus.reloadStoredEntities()
        }
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard engine === syncEngine else { return nil }
        let changes = syncEngine.state.pendingRecordZoneChanges
            .filter { context.options.scope.contains($0) }
        let queued = Set(changes)
        let ids = store.pending.map { recordID($0.key) }
            .filter { queued.contains(.saveRecord($0)) }
        let wanted = Set(ids)
        let settled = changes.filter { change in
            if case .saveRecord(let id) = change { return !wanted.contains(id) }
            return false
        }
        syncEngine.state.remove(pendingRecordZoneChanges: settled)
        var remaining = ids.filter { !deferredRecords.contains($0) }[...]
        while !remaining.isEmpty {
            let batch = Array(remaining.prefix(100))
            remaining = remaining.dropFirst(batch.count)
            guard let records = await prepareBatch(batch, engine: syncEngine) else { return nil }
            if !records.isEmpty { return CKSyncEngine.RecordZoneChangeBatch(recordsToSave: records) }
        }
        return nil
    }

    private func prepareBatch(_ batch: [CKRecord.ID], engine sync: CKSyncEngine) async -> [CKRecord]? {
        do {
            // Read the full server records for only the changed IDs. This preserves fields
            // this version cannot decode, including assets, and provides the current change tags.
            let base = try await sync.database.records(for: batch)
            guard engine === sync else { return nil }
            return prepareRecords(batch, base: base, engine: sync)
        } catch {
            Self.logger.notice("Record preparation deferred: \(error.localizedDescription, privacy: .private)")
            scheduleRetry(after: (error as? CKError)?.retryAfterSeconds ?? 30)
            return nil
        }
    }

    private func prepareRecords(
        _ ids: [CKRecord.ID], base: [CKRecord.ID: Result<CKRecord, any Error>], engine: CKSyncEngine
    ) -> [CKRecord]? {
        let existing = ids.compactMap { id in try? base[id]?.get() }
        do {
            try receive(existing, acknowledgementsOnly: true)
        } catch {
            suspendAfterStoreError(error)
            return nil
        }
        let pending = Dictionary(uniqueKeysWithValues: store.pending.map { (recordID($0.key), $0) })
        var records: [CKRecord] = []
        for id in ids {
            guard let entity = pending[id], let result = base[id] else { continue }
            do {
                records.append(try prepareRecord(entity, result: result, engine: engine))
            } catch {
                deferredRecords.insert(id)
                monitor.changeFailed(id.recordName, SyncFailure(error))
                Self.logger.notice("Record preparation deferred: \(error.localizedDescription, privacy: .private)")
                scheduleRetry(after: (error as? CKError)?.retryAfterSeconds ?? 60)
            }
        }
        engine.state.remove(pendingRecordZoneChanges: ids.filter { pending[$0] == nil }.map { .saveRecord($0) })
        return records
    }

    private func prepareRecord(
        _ entity: SyncEntity, result: Result<CKRecord, any Error>, engine: CKSyncEngine
    ) throws -> CKRecord {
        switch result {
        case .success(let base):
            _ = try CloudRecordMapper.entity(from: base)
            return try CloudRecordMapper.makeRecord(entity, zone: zone, base: base)
        case .failure(let error):
            if let cloudError = error as? CKError {
                if cloudError.code == .unknownItem { return try CloudRecordMapper.makeRecord(entity, zone: zone) }
                if cloudError.code == .zoneNotFound {
                    engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zone))])
                }
            }
            throw error
        }
    }

    private func scheduleRetry(after delay: Double) {
        guard retry == nil else { return }
        retry = Task {
            try? await Task.sleep(for: .seconds(max(5, delay)))
            retry = nil
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    private func suspendAfterStoreError(_ error: any Error) {
        Self.logger.error("Sync storage write failed: \(error.localizedDescription, privacy: .private)")
        let previous = engine
        engine = nil
        Task { await previous?.cancelOperations() }
        scheduleRetry(after: 30)
    }
}

private extension CloudFocusSync {
    func startCatchUp() {
        guard catchUpTask == nil else { return }
        catchUpTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(45))
                guard !Task.isCancelled, let self, let sync = self.engine else { continue }
                await self.checkForMissedChanges(using: sync)
            }
        }
    }

    func checkForMissedChanges(using sync: CKSyncEngine) async {
        var cursor = store.catchUpCursor
        let generation = zoneGeneration
        do {
            let changes = try await sync.database.databaseChanges(since: CloudCatchUpCursor.decode(cursor.database))
            guard engine === sync, generation == zoneGeneration else { return }
            if changes.deletions.contains(where: { $0.zoneID == zone }) {
                // Let the engine apply zone resets once through its own database cursor.
                // Applying the same deletion twice could erase a newer local edit.
                try await sync.fetchChanges()
                guard engine === sync, generation == zoneGeneration else { return }
                cursor.zone = nil
            }
            let nextDatabase = try CloudCatchUpCursor.encode(changes.changeToken)
            if changes.modifications.contains(where: { $0.zoneID == zone }) {
                try await catchUpZone(using: sync, cursor: cursor, nextDatabase: nextDatabase)
            } else {
                cursor.database = nextDatabase
                _ = try store.receive([], catchUpCursor: cursor)
            }
        } catch let error as CKError where error.code == .changeTokenExpired {
            guard engine === sync, generation == zoneGeneration else { return }
            do {
                _ = try store.receive([], catchUpCursor: CloudCatchUpCursor())
            } catch {
                suspendAfterStoreError(error)
            }
        } catch {
            Self.logger.debug("Background catch-up deferred (code \((error as NSError).code))")
        }
    }

    func catchUpZone(using sync: CKSyncEngine, cursor original: CloudCatchUpCursor, nextDatabase: Data) async throws {
        var cursor = original
        let generation = zoneGeneration
        while !Task.isCancelled {
            let token = try CloudCatchUpCursor.decode(cursor.zone)
            let changes = try await sync.database.recordZoneChanges(inZoneWith: zone, since: token)
            guard engine === sync, generation == zoneGeneration else { return }
            let records = try changes.modificationResultsByID.values.map { try $0.get().record }
            let removed = changes.deletions.compactMap { RecordKey(name: $0.recordID.recordName) }
            cursor.zone = try CloudCatchUpCursor.encode(changes.changeToken)
            if !changes.moreComing { cursor.database = nextDatabase }
            try receive(records, deletions: removed, catchUpCursor: cursor)
            enqueuePending()
            Self.logger.info("Background catch-up fetched \(records.count) changed and \(removed.count) removed records")
            if !changes.moreComing { return }
        }
    }
}

extension SyncFailure {
    init(_ error: any Error) {
        guard let error = error as? CKError else {
            self = error is URLError ? .network : .lasting
            return
        }
        self = switch error.code {
        case .networkUnavailable, .networkFailure: .network
        case .notAuthenticated: .signedOut
        case .quotaExceeded: .storageFull
        case .serviceUnavailable, .requestRateLimited, .zoneBusy, .accountTemporarilyUnavailable, .operationCancelled,
             // Reported again for each record or zone, or solved by the next request.
             .partialFailure, .zoneNotFound, .userDeletedZone, .changeTokenExpired, .serverRecordChanged: .temporary
        default: .lasting
        }
    }
}
