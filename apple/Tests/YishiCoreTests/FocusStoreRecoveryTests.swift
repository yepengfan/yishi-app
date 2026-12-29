import Foundation
import Testing
@testable import YishiCore

/// A file that cannot be read in full is copied first, and every readable record stays.
@MainActor
@Suite("Damaged data file")
final class FocusStoreRecoveryTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_798_409_142))
    private var url: URL { folder.appendingPathComponent("focus-store.json") }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func open() -> PomodoroEngine {
        PomodoroEngine(clock: clock, store: LocalFocusStore(fileURL: url, clock: clock))
    }

    private var copies: [String] {
        get throws {
            try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains(".damaged-") }.sorted()
        }
    }

    @discardableResult
    private func fill() throws -> PomodoroEngine {
        let engine = open()
        for number in 1...5 { _ = engine.addTask(title: "Task \(number)", deadline: clock.now(), reminder: .atTime) }
        let queue = try #require(engine.addQueue(name: "Books", cadence: .daily(targetMinutes: 30), firstItemTitle: "One"))
        _ = engine.appendQueueItem(to: queue.id, title: "Two")
        engine.launchFocus(on: engine.tasks[0].id)
        clock.advance(by: 60)
        engine.stopFocusSession()
        return engine
    }

    private func edit(_ change: (inout [String: Any]) throws -> Void) throws {
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        try change(&fields)
        try JSONSerialization.data(withJSONObject: fields).write(to: url)
    }

    private func editRecord(_ list: String, _ index: Int, _ change: (inout [String: Any]) -> Void) throws {
        try edit { fields in
            var records = try #require(fields[list] as? [[String: Any]])
            change(&records[index])
            fields[list] = records
        }
    }

    @Test func aFileFromVersion0122OpensUnchanged() throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/store-0.1.22-local.json")
        try FileManager.default.copyItem(at: fixture, to: url)
        let store = LocalFocusStore(fileURL: url)
        let snapshot = try #require(try store.load())
        #expect(store.status == FocusStorageStatus())
        #expect(snapshot.tasks.map(\.title).sorted() == ["Quarterly report / draft", "Water the plants"])
        #expect(snapshot.tasks.first { $0.reminder == .oneHourBefore }?.steps.map(\.title) == ["Outline", "Charts"])
        #expect(snapshot.queues.first?.items.map(\.title) == ["Chapter 1", "Chapter 2"])
        #expect(snapshot.sessions.map(\.actualSeconds) == [900, 600])
        #expect(snapshot.timer != nil)
        #expect(try Data(contentsOf: url) == Data(contentsOf: fixture))
        #expect(try copies.isEmpty)
    }

    @Test func aCutOffFileKeepsItsBytesAndItsReadableTasks() throws {
        try fill()
        let whole = try Data(contentsOf: url)
        let cut = try #require(whole.range(of: Data("Task 2".utf8))).lowerBound
        let damaged = whole.prefix(cut)
        try damaged.write(to: url)

        let engine = open()
        #expect(!engine.tasks.isEmpty)
        #expect(engine.queues.count == 1)
        #expect(engine.sessions.count == 1)
        #expect(!engine.tasks.contains { $0.title == "Task 2" })
        let recovery = try #require(engine.storageStatus.recovery)
        #expect(recovery.damagedPlaces >= 1)
        #expect(recovery.copyName == "focus-store.damaged-2026-12-27-220642.json")
        #expect(try copies == [recovery.copyName])
        #expect(try Data(contentsOf: folder.appendingPathComponent(try #require(recovery.copyName))) == damaged)

        engine.selectDuration(minutes: 30)
        #expect(open().tasks == engine.tasks)
        #expect(try copies.count == 1)
    }

    @Test func aFileWithoutAnyReadableContentIsStillKept() throws {
        let noise = Data([0, 1, 2, 255])
        try noise.write(to: url)
        let engine = open()
        #expect(engine.tasks.isEmpty)
        _ = engine.addTask(title: "New")
        let copy = try #require(try copies.first)
        #expect(try Data(contentsOf: folder.appendingPathComponent(copy)) == noise)
        #expect(open().tasks.map(\.title) == ["New"])
    }

    @Test(arguments: ["tasks", "sessions", "queues"])
    func damageInsideOneRecordLeavesTheOthers(list: String) throws {
        let before = try fill()
        var text = try String(contentsOf: url, encoding: .utf8)
        // Removes the quote that ends one title, which turns strings and structure around until the next record.
        let title = ["tasks": "Task 3", "sessions": "Task 5", "queues": "Books"][list] ?? ""
        let start = try #require(text.range(of: "\"\(list)\" : ["))
        let quote = try #require(text.range(of: "\(title)\"", range: start.upperBound..<text.endIndex))
        text.replaceSubrange(quote, with: title)
        try Data(text.utf8).write(to: url)

        let engine = open()
        #expect(engine.storageStatus.recovery?.damagedPlaces == 1)
        #expect(engine.tasks == before.tasks.filter { list != "tasks" || $0.title != "Task 3" })
        #expect(engine.sessions == (list == "sessions" ? [] : before.sessions))
        #expect(engine.queues == (list == "queues" ? [] : before.queues))
    }

    @Test func anUnknownColorIsSetAsideAndComesBackAfterAnUpdate() throws {
        let before = try fill()
        try editRecord("queues", 0) { $0["accent"] = "violet" }
        let old = open()
        #expect(old.tasks == before.tasks)
        #expect(old.queues.isEmpty)
        #expect(old.storageStatus.recovery?.unreadCount == 1)
        _ = old.addTask(title: "Written by the older version")
        #expect(open().storageStatus.recovery?.unreadCount == 1)

        // The updated version knows the value. Here the kept bytes change instead of the app.
        try edit { fields in
            var recovery = try #require(fields["recovery"] as? [String: Any])
            var unread = try #require(recovery["unread"] as? [[String: Any]])
            let json = try #require((unread[0]["json"] as? String).flatMap { Data(base64Encoded: $0) })
            let known = try #require(String(bytes: json, encoding: .utf8)).replacingOccurrences(of: "violet", with: "slate")
            unread[0]["json"] = Data(known.utf8).base64EncodedString()
            recovery["unread"] = unread
            fields["recovery"] = recovery
        }
        let updated = open()
        #expect(updated.queues.map(\.accent) == [.slate])
        #expect(updated.queues.first?.items == before.queues.first?.items)
        #expect(updated.tasks.count == before.tasks.count + 1)
        #expect(updated.storageStatus.recovery?.unreadCount == 0)
        #expect(open().queues == updated.queues)
        #expect(try copies.count == 1)
    }

    @Test func anUnknownReminderKeepsTheTaskAndTheFullRecord() throws {
        let before = try fill()
        try editRecord("tasks", 0) { $0["reminder"] = "atSunrise" }
        let engine = open()
        #expect(engine.tasks.map(\.id) == before.tasks.map(\.id))
        #expect(engine.tasks[0].reminder == nil)
        #expect(engine.storageStatus.recovery?.unreadCount == 1)
        #expect(try copies.count == 1)
    }

    @Test func oneUnknownItemLeavesItsQueueAndTheOtherItems() throws {
        try fill()
        try editRecord("queues", 0) { queue in
            guard var items = queue["items"] as? [[String: Any]] else { return }
            items[0]["createdAt"] = ["from": "a newer version"]
            queue["items"] = items
        }
        let engine = open()
        #expect(engine.queues.first?.items.map(\.title) == ["Two"])
        #expect(engine.storageStatus.recovery?.unreadCount == 1)
    }

    @Test func onlyTheNewestThreeCopiesStay() throws {
        try fill()
        for number in 0..<5 {
            clock.advance(by: 86_400)
            try Data("damaged \(number)".utf8).write(to: url)
            _ = open()
        }
        #expect(try copies == [
            "focus-store.damaged-2026-12-30-220642.json", "focus-store.damaged-2026-12-31-220642.json",
            "focus-store.damaged-2027-01-01-220642.json"
        ])
    }

    @Test func theSameBytesAreCopiedOnce() throws {
        for _ in 0..<2 {
            try Data("damaged".utf8).write(to: url)
            _ = open()
            clock.advance(by: 60)
        }
        #expect(try copies.count == 1)
    }

    @Test func withoutRoomForTheCopyNothingIsWritten() throws {
        try fill()
        try editRecord("queues", 0) { $0["accent"] = "violet" }
        let damaged = try Data(contentsOf: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let engine = open()
        _ = engine.addTask(title: "In memory")
        #expect(engine.storageStatus.saveFailure != nil)
        #expect(engine.tasks.count == 6)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(try Data(contentsOf: url) == damaged)
        #expect(try copies.isEmpty)

        engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        #expect(engine.storageStatus.saveFailure == nil)
        #expect(engine.storageStatus.recovery?.copyName == (try copies.first))
        #expect(open().tasks.count == 6)
    }
}
