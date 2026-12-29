import Foundation
import Testing
@testable import YishiCore

/// A file that is there but cannot be opened, and a save that fails.
@MainActor
@Suite("Closed data file")
final class ClosedDataFileTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_798_409_142))
    private var url: URL { folder.appendingPathComponent("focus-store.json") }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let engine = open()
        let task = try #require(engine.addTask(title: "Report"))
        engine.launchFocus(on: task.id)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }

    private func open() -> PomodoroEngine {
        PomodoroEngine(clock: clock, store: LocalFocusStore(fileURL: url, clock: clock))
    }

    private func setClosed(_ closed: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: closed ? 0o000 : 0o600], ofItemAtPath: url.path)
    }

    private func setFolderWritable(_ writable: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: writable ? 0o700 : 0o500], ofItemAtPath: folder.path)
    }

    private var names: [String] { get throws { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() } }

    @Test func aMissingFileIsAFreshStart() throws {
        try FileManager.default.removeItem(at: folder)
        let engine = open()
        #expect(engine.storageStatus == FocusStorageStatus())
        _ = engine.addTask(title: "First")
        #expect(open().tasks.map(\.title) == ["First"])
    }

    @Test func aClosedFileTakesNoChangeAndLoadsOnceItOpens() throws {
        let bytes = try Data(contentsOf: url)
        try setClosed(true)
        let engine = open()
        var widgets = 0
        engine.observeTaskWidgetChanges { _ in widgets += 1 }
        guard case .waiting(let failure) = engine.storageStatus.access else {
            Issue.record("The engine should wait")
            return
        }
        #expect(failure.domain == NSCocoaErrorDomain)
        #expect(failure.code == CocoaError.Code.fileReadNoPermission.rawValue)

        _ = engine.addTask(title: "Too early")
        engine.selectDuration(minutes: 40)
        #expect(engine.tasks.isEmpty)
        #expect(engine.selectedDurationMinutes == 25)
        // In the background, and with the device locked, only the retry happens.
        for _ in 0..<5 {
            engine.retryStorage(isAppActive: false, isDeviceUnlocked: true)
            engine.retryStorage(isAppActive: true, isDeviceUnlocked: false)
            clock.advance(by: 10)
        }
        #expect(!engine.storageStatus.isReady)
        #expect(widgets == 0)
        #expect(try names == ["focus-store.json"])

        try setClosed(false)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(engine.openStorage())
        #expect(engine.tasks.map(\.title) == ["Report"])
        #expect(engine.activeSession?.taskTitle == "Report")
        #expect(engine.storageStatus == FocusStorageStatus())
        #expect(widgets > 0)
    }

    @Test func afterAFewSecondsInTheOpenAppTheFileMovesAsideUnread() throws {
        let bytes = try Data(contentsOf: url)
        try setClosed(true)
        let engine = open()
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        clock.advance(by: 2)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(!engine.storageStatus.isReady)
        clock.advance(by: 1)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(engine.storageStatus.isReady)
        let recovery = try #require(engine.storageStatus.recovery)
        #expect(recovery.couldNotOpen)
        let copy = folder.appendingPathComponent(try #require(recovery.copyName))
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        #expect(try Data(contentsOf: copy) == bytes)
        _ = engine.addTask(title: "After")
        #expect(open().tasks.map(\.title) == ["After"])
    }

    @Test func aLockDuringTheRetriesStartsTheCountAgain() throws {
        try setClosed(true)
        let engine = open()
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        clock.advance(by: 2)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: false)
        clock.advance(by: 2)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(!engine.storageStatus.isReady)
    }

    @Test func aFileThatCannotMoveEitherIsNeverWritten() throws {
        let bytes = try Data(contentsOf: url)
        try setClosed(true)
        try setFolderWritable(false)
        let engine = open()
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        clock.advance(by: 3)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        _ = engine.addTask(title: "In memory")
        #expect(engine.tasks.map(\.title) == ["In memory"])
        #expect(engine.storageStatus.isReady)
        #expect(engine.storageStatus.saveFailure != nil)
        try setClosed(false)
        #expect(try Data(contentsOf: url) == bytes)

        try setFolderWritable(true)
        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(engine.storageStatus.saveFailure == nil)
        #expect(open().tasks.map(\.title) == ["In memory"])
        let copy = try #require(engine.storageStatus.recovery?.copyName)
        #expect(try Data(contentsOf: folder.appendingPathComponent(copy)) == bytes)
    }

    @Test func aFailedSaveStaysKnownUntilASaveWorks() throws {
        let engine = open()
        var reported: [FocusStorageStatus] = []
        engine.observeStorageStatus { reported.append($0) }
        try setFolderWritable(false)
        _ = engine.addTask(title: "Unsaved")
        let first = try #require(engine.storageStatus.saveFailure)
        clock.advance(by: 60)
        engine.selectDuration(minutes: 40)
        #expect(engine.storageStatus.saveFailure?.date == first.date)
        try engine.reloadStoredEntities()
        #expect(engine.tasks.count == 2)
        #expect(engine.storageStatus.saveFailure != nil)

        try setFolderWritable(true)
        engine.retryStorage(isAppActive: false, isDeviceUnlocked: true)
        #expect(engine.storageStatus.saveFailure == nil)
        #expect(open().tasks.count == 2)
        #expect(reported.map { $0.saveFailure == nil } == [true, false, true])
    }
}
