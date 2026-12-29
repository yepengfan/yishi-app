import Foundation
import Observation

/// Why iCloud sync stopped. A missing network is not one of them, because sync goes on by itself.
public enum SyncProblem: String, CaseIterable, Sendable {
    /// The device uses another iCloud account than the one this data belongs to.
    case otherAccount
    case storageFull
    /// iCloud refuses the same change again and again.
    case keepsFailing
}

/// What a failed request says about the next one.
public enum SyncFailure: Sendable {
    case network
    /// The server is busy and accepts the same request later.
    case temporary
    case signedOut
    case storageFull
    case lasting
}

public enum SyncState: Equatable, Sendable {
    case upToDate, syncing, waitingForNetwork, restoring, signedOut, stopped
}

/// Collects what sync reports and says honestly how it is doing.
@MainActor
@Observable
public final class SyncMonitor {
    /// A lasting failure can still be a single bad answer, so only this many in a row count.
    private static let failureLimit = 3
    private static let acknowledgedKey = "sync.acknowledgedProblem"

    private var isOnline = true
    private var isSignedOut = false
    private var isWorking = false
    private var hasFetched = false
    private var hasPendingChanges = false
    private var isRestoring = false
    private var usesOtherAccount = false
    private var isStorageFull = false
    private var requestFailures = 0
    private var changeFailures: [String: Int] = [:]
    private var acknowledged: SyncProblem?
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        acknowledged = defaults.string(forKey: Self.acknowledgedKey).flatMap(SyncProblem.init)
    }

    public var problem: SyncProblem? {
        if isSignedOut { return nil }
        if usesOtherAccount { return .otherAccount }
        if isStorageFull { return .storageFull }
        let mostFailures = max(requestFailures, changeFailures.values.max() ?? 0)
        return mostFailures >= Self.failureLimit ? .keepsFailing : nil
    }

    /// The problem to tell the person about. Nil once they have seen it, until it is solved and comes back.
    public var unseenProblem: SyncProblem? { problem == acknowledged ? nil : problem }

    public var state: SyncState {
        if isSignedOut { return .signedOut }
        if problem != nil { return .stopped }
        if !isOnline { return .waitingForNetwork }
        if isRestoring { return .restoring }
        return isWorking || hasPendingChanges || !hasFetched ? .syncing : .upToDate
    }

    /// True while records that are missing here can arrive from iCloud.
    public var canRestore: Bool { !isSignedOut && problem == nil }

    public func acknowledgeProblem() { setAcknowledged(problem) }

    // MARK: - Reports from sync

    public func networkChanged(isOnline: Bool) { self.isOnline = isOnline }

    public func pendingChanged(_ hasPendingChanges: Bool) { self.hasPendingChanges = hasPendingChanges }

    public func began(isRestoring: Bool) {
        isWorking = true
        if isRestoring { self.isRestoring = true }
    }

    public func ended() { isWorking = false }

    public func accountFound(isSame: Bool) {
        isSignedOut = false
        isOnline = true
        usesOtherAccount = !isSame
        if isSame { solved(.otherAccount) }
    }

    /// Everything on the server has arrived.
    public func fetched() {
        isOnline = true
        hasFetched = true
        isRestoring = false
        requestFailures = 0
        solveFailures()
    }

    public func requestFailed(_ failure: SyncFailure) {
        hasFetched = false
        note(failure)
        if failure == .lasting { requestFailures += 1 }
    }

    public func changeFailed(_ id: String, _ failure: SyncFailure) {
        note(failure)
        if failure == .lasting { changeFailures[id, default: 0] += 1 }
    }

    public func changesSaved(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        isStorageFull = false
        solved(.storageFull)
        for id in ids { changeFailures[id] = nil }
        solveFailures()
    }

    private func note(_ failure: SyncFailure) {
        switch failure {
        case .network: isOnline = false
        case .signedOut: isSignedOut = true
        case .storageFull: isStorageFull = true
        case .temporary, .lasting: break
        }
    }

    private func solveFailures() {
        if requestFailures == 0, changeFailures.isEmpty, !hasPendingChanges { solved(.keepsFailing) }
    }

    private func solved(_ problem: SyncProblem) {
        if acknowledged == problem { setAcknowledged(nil) }
    }

    private func setAcknowledged(_ problem: SyncProblem?) {
        acknowledged = problem
        defaults.set(problem?.rawValue, forKey: Self.acknowledgedKey)
    }
}

/// The one message at the top of the Tasks list. It exists only while something is really wrong.
public enum DataNotice: Equatable, Sendable {
    public enum Rest: Sendable {
        /// Anything saved in iCloud is restored automatically.
        case fromICloud
        case onlyInCopy
        /// The records are intact but hold values of a newer version.
        case afterUpdate
    }

    case notSaved(isDiskFull: Bool)
    case notFullyRead(Rest)
    case syncStopped(SyncProblem)

    @MainActor
    public init?(storage: FocusStorageStatus, sync: SyncMonitor?) {
        if let failure = storage.saveFailure {
            self = .notSaved(isDiskFull: failure.isDiskFull)
        } else if let recovery = storage.recovery, recovery.isUnseen {
            if recovery.damagedPlaces == 0, !recovery.couldNotOpen {
                self = .notFullyRead(.afterUpdate)
            } else {
                self = .notFullyRead(sync?.canRestore == true ? .fromICloud : .onlyInCopy)
            }
        } else if let problem = sync?.unseenProblem {
            self = .syncStopped(problem)
        } else {
            return nil
        }
    }
}
