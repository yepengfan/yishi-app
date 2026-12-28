import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("State of iCloud sync")
final class SyncMonitorTests {
    private let suite = "SyncMonitorTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let sync: SyncMonitor

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        sync = SyncMonitor(defaults: defaults)
    }

    deinit { UserDefaults().removePersistentDomain(forName: suite) }

    private func run(_ monitor: SyncMonitor? = nil) {
        let monitor = monitor ?? sync
        monitor.began(isRestoring: false)
        monitor.accountFound(isSame: true)
        monitor.fetched()
        monitor.ended()
    }

    @Test func upToDateNeedsAFinishedFetchAndAnEmptyOutbox() {
        #expect(sync.state == .syncing)
        sync.began(isRestoring: false)
        sync.accountFound(isSame: true)
        #expect(sync.state == .syncing)
        sync.fetched()
        sync.ended()
        #expect(sync.state == .upToDate)
        sync.pendingChanged(true)
        #expect(sync.state == .syncing)
        sync.pendingChanged(false)
        sync.requestFailed(.temporary)
        #expect(sync.state == .syncing)
        #expect(sync.problem == nil)
    }

    @Test func aMissingNetworkIsNoProblem() {
        run()
        sync.networkChanged(isOnline: false)
        #expect(sync.state == .waitingForNetwork)
        #expect(sync.problem == nil)
        for _ in 0..<5 { sync.requestFailed(.network) }
        #expect(sync.problem == nil)
        run()
        #expect(sync.state == .upToDate)
    }

    @Test func aPersonWithoutICloudGetsNoMessage() {
        sync.requestFailed(.signedOut)
        #expect(sync.state == .signedOut)
        #expect(sync.unseenProblem == nil)
        #expect(!sync.canRestore)
    }

    @Test func missingRecordsAreRestoredUntilTheFetchIsDone() {
        sync.began(isRestoring: true)
        sync.accountFound(isSame: true)
        #expect(sync.state == .restoring)
        sync.networkChanged(isOnline: false)
        #expect(sync.state == .waitingForNetwork)
        sync.networkChanged(isOnline: true)
        sync.fetched()
        sync.ended()
        #expect(sync.state == .upToDate)
    }

    @Test func aSeenProblemStaysQuietUntilItComesBack() {
        sync.accountFound(isSame: false)
        #expect(sync.state == .stopped)
        #expect(sync.unseenProblem == .otherAccount)
        sync.acknowledgeProblem()
        #expect(sync.unseenProblem == nil)
        #expect(sync.state == .stopped)

        let relaunched = SyncMonitor(defaults: defaults)
        relaunched.accountFound(isSame: false)
        #expect(relaunched.unseenProblem == nil)
        relaunched.changeFailed("a", .storageFull)
        relaunched.accountFound(isSame: true)
        #expect(relaunched.unseenProblem == .storageFull)
        relaunched.changesSaved(["a"])
        relaunched.accountFound(isSame: false)
        #expect(relaunched.unseenProblem == .otherAccount)
    }

    @Test func oneRefusedChangeCountsOnlyWhenItKeepsFailing() {
        run()
        sync.changeFailed("a", .lasting)
        sync.changeFailed("b", .lasting)
        sync.changeFailed("a", .lasting)
        #expect(sync.problem == nil)
        sync.changeFailed("a", .lasting)
        #expect(sync.problem == .keepsFailing)
        sync.acknowledgeProblem()
        sync.changesSaved(["a", "b"])
        #expect(sync.problem == nil)
        for _ in 0..<3 { sync.changeFailed("c", .lasting) }
        #expect(sync.unseenProblem == .keepsFailing)
    }

    @Test func theMostUrgentMessageComesFirst() {
        var storage = FocusStorageStatus()
        #expect(DataNotice(storage: storage, sync: sync) == nil)
        sync.accountFound(isSame: false)
        #expect(DataNotice(storage: storage, sync: sync) == .syncStopped(.otherAccount))
        storage.recovery = FocusStorageRecovery(date: .now, copyName: "copy", damagedPlaces: 1)
        #expect(DataNotice(storage: storage, sync: sync) == .notFullyRead(.onlyInCopy))
        sync.accountFound(isSame: true)
        #expect(DataNotice(storage: storage, sync: sync) == .notFullyRead(.fromICloud))
        #expect(DataNotice(storage: storage, sync: nil) == .notFullyRead(.onlyInCopy))
        storage.recovery = FocusStorageRecovery(
            date: .now, copyName: "copy", unread: [UnreadRecord(.queues, position: 0, json: Data())]
        )
        #expect(DataNotice(storage: storage, sync: sync) == .notFullyRead(.afterUpdate))
        storage.saveFailure = FocusStorageFailure(CocoaError(.fileWriteNoPermission), at: .now)
        #expect(DataNotice(storage: storage, sync: sync) == .notSaved(isDiskFull: false))
        storage.saveFailure = FocusStorageFailure(CocoaError(.fileWriteOutOfSpace), at: .now)
        #expect(DataNotice(storage: storage, sync: sync) == .notSaved(isDiskFull: true))
    }

    @Test func aMessageNeedsAKeptCopyAndSomethingStillMissing() {
        #expect(!FocusStorageRecovery(date: .now, damagedPlaces: 1).isUnseen)
        #expect(!FocusStorageRecovery(date: .now, copyName: "copy").isUnseen)
        #expect(FocusStorageRecovery(date: .now, copyName: "copy", couldNotOpen: true).isUnseen)
    }
}
