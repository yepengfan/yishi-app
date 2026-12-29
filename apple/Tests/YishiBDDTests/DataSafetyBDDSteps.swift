import Foundation
import Testing
@testable import YishiCore

/// A real data file in a folder of its own.
@MainActor
final class DataSafetyBDDWorld {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    var original = Data()
    let unsaved = UnsavedChanges()
    let editorID = UUID()
    var openedOtherTask = false
    private let suite = "DataSafetyBDD.\(UUID().uuidString)"
    lazy var monitor = SyncMonitor(defaults: UserDefaults(suiteName: suite) ?? .standard)
    var url: URL { folder.appendingPathComponent("focus-store.json") }

    func write(_ snapshot: FocusStoreSnapshot, change: (String) -> String = { $0 }) throws {
        try LocalFocusStore(fileURL: url).save(snapshot)
        original = Data(change(try String(contentsOf: url, encoding: .utf8)).utf8)
        try original.write(to: url)
    }

    func setPermissions(_ value: Int, of url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: value], ofItemAtPath: url.path)
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }
}

@MainActor
enum DataSafetyBDDSteps {
    private static func snapshot(_ titles: [String]) -> FocusStoreSnapshot {
        FocusStoreSnapshot(tasks: titles.map { TaskItem(title: $0, createdAt: YishiBDDWorld.referenceDate) })
    }

    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        let file = #"a data file with the tasks "([^"]+)" and "([^"]+)""#
        try registry.register(file) { world, captures in
            try world.dataSafety.write(snapshot(captures))
        }
        try registry.register(file + " and a queue in an unknown color") { world, captures in
            var content = snapshot(captures)
            content.queues = [BudgetedQueue(name: "Books", cadence: .daily(targetMinutes: 30), accent: .slate)]
            try world.dataSafety.write(content) { $0.replacingOccurrences(of: "slate", with: "violet") }
        }
        try registry.register(file + " that ends in the middle") { world, captures in
            try world.dataSafety.write(snapshot(captures)) { text in
                text.range(of: captures[1]).map { String(text[..<$0.lowerBound]) } ?? text
            }
        }
        try registry.register(file + " that cannot be opened") { world, captures in
            try world.dataSafety.write(snapshot(captures))
            try world.dataSafety.setPermissions(0, of: world.dataSafety.url)
        }
        try registry.register("the app opens the data file") { world, _ in
            world.engine = PomodoroEngine(
                clock: world.clock, store: LocalFocusStore(fileURL: world.dataSafety.url, clock: world.clock)
            )
        }
        try registry.register("I add a task to the opened file named \"([^\"]+)\"") { world, captures in
            _ = world.engine.addTask(title: captures[0])
        }
        try registry.register("the tasks are \"([^\"]+)\" and \"([^\"]+)\"") { world, captures in
            #expect(world.engine.tasks.map(\.title).sorted() == captures.sorted())
        }
        try registry.register("the original data file is kept under a dated name") { world, _ in
            let name = try #require(world.engine.storageStatus.recovery?.copyName)
            let copy = try Data(contentsOf: world.dataSafety.folder.appendingPathComponent(name))
            #expect(copy == world.dataSafety.original)
        }
        try registerFailureSteps(on: registry)
        try registerEditorSteps(on: registry)
        try registerDeletionSteps(on: registry)
        try registerMessageSteps(on: registry)
    }

    private static func registerEditorSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("an open task form on \"([^\"]+)\"") { world, captures in
            world.openedTask = world.engine.addTask(title: captures[0])
        }
        try registry.register("I rename it to \"([^\"]*)\" and choose another task") { world, captures in
            let opened = try #require(world.openedTask)
            let safety = world.dataSafety, engine = world.engine
            let before = TaskDraft(opened, calendar: .current)
            var draft = before
            draft.title = TaskDraft.singleLine(captures[0])
            safety.unsaved.open(.init(id: safety.editorID, isSheet: false) { [draft] in
                engine.updateTask(opened.id, from: opened, to: draft)
            } close: {})
            safety.unsaved.update(safety.editorID, hasChanges: draft != before, canSave: !draft.title.isEmpty)
            safety.unsaved.leave { safety.openedOtherTask = true }
        }
        try registry.register("the app asks (whether to save|without offering to save)") { world, captures in
            #expect(world.dataSafety.unsaved.askingEditor == world.dataSafety.editorID)
            #expect(world.dataSafety.unsaved.canSave == (captures[0] == "whether to save"))
            #expect(!world.dataSafety.openedOtherTask)
        }
        try registry.register("I choose to (save|discard the changes)") { world, captures in
            world.dataSafety.unsaved.answer(captures[0] == "save" ? .save : .discard)
        }
        try registry.register("the task is named \"([^\"]+)\" and the other task is open") { world, captures in
            #expect(world.engine.tasks.map(\.title) == captures)
            #expect(world.dataSafety.openedOtherTask)
        }
    }

    private static func registerDeletionSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the open tasks \"([^\"]+)\", \"([^\"]+)\" and \"([^\"]+)\"") { world, captures in
            for title in captures.reversed() { _ = world.engine.addTask(title: title, reminder: .atTime, notes: title) }
        }
        try registry.register("I delete \"([^\"]+)\" and undo it after (\\d+) seconds") { world, captures in
            let task = try world.task(titled: captures[0])
            world.engine.deleteTask(task.id)
            #expect(world.engine.pendingDeletion?.title == captures[0])
            world.clock.advance(by: try #require(Double(captures[1])))
            world.engine.tick()
            world.engine.undoDeletion()
        }
        try registry.register("the open tasks are \"([^\"]+)\", \"([^\"]+)\" and \"([^\"]+)\" again") { world, captures in
            #expect(world.engine.tasks.map(\.title) == captures)
            #expect(world.engine.tasks.map(\.notes) == captures)
        }
        try registry.register("\"([^\"]+)\" is gone from the app and from the data file") { world, captures in
            #expect(!world.engine.tasks.contains { $0.title == captures[0] })
            let saved = try world.store.load()
            #expect(saved?.tasks == world.engine.tasks)
        }
    }

    private static func registerMessageSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        func notice(_ world: YishiBDDWorld) -> DataNotice? {
            DataNotice(storage: world.engine.storageStatus, sync: world.dataSafety.monitor)
        }
        try registry.register("the message about the failed save shows") { world, _ in
            #expect(notice(world) == .notSaved(isDiskFull: false))
        }
        try registry.register("the message says that the original file is kept") { world, _ in
            #expect(notice(world) == .notFullyRead(.fromICloud))
            #expect(DataNotice(storage: world.engine.storageStatus, sync: nil) == .notFullyRead(.onlyInCopy))
        }
        try registry.register("I hide the message") { world, _ in
            world.engine.acknowledgeRecovery()
            world.dataSafety.monitor.acknowledgeProblem()
        }
        try registry.register("no message shows") { world, _ in #expect(notice(world) == nil) }
        try registry.register("iCloud sync is up to date") { world, _ in
            world.dataSafety.monitor.accountFound(isSame: true)
            world.dataSafety.monitor.fetched()
            #expect(world.dataSafety.monitor.state == .upToDate)
        }
        try registry.register("the network is missing") { world, _ in
            world.dataSafety.monitor.networkChanged(isOnline: false)
        }
        try registry.register("the device changes to another iCloud account") { world, _ in
            world.dataSafety.monitor.accountFound(isSame: false)
        }
        try registry.register("sync (waits for the network|is stopped) and (a|no) message shows") { world, captures in
            let isStopped = captures[0] == "is stopped"
            #expect(world.dataSafety.monitor.state == (isStopped ? .stopped : .waitingForNetwork))
            #expect(notice(world) == (captures[1] == "a" ? .syncStopped(.otherAccount) : nil))
        }
    }

    private static func registerFailureSteps(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("the app waits and the data file is unchanged") { world, _ in
            #expect(!world.engine.storageStatus.isReady)
            _ = world.engine.addTask(title: "Too early")
            let names = try FileManager.default.contentsOfDirectory(atPath: world.dataSafety.folder.path)
            #expect(names == ["focus-store.json"])
        }
        try registry.register("the data file can be opened again") { world, _ in
            try world.dataSafety.setPermissions(0o600, of: world.dataSafety.url)
            let content = try Data(contentsOf: world.dataSafety.url)
            #expect(content == world.dataSafety.original)
            world.engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        }
        try registry.register("there is no room to save") { world, _ in
            try world.dataSafety.setPermissions(0o500, of: world.dataSafety.folder)
        }
        try registry.register("the app knows that the change is not saved") { world, _ in
            #expect(world.engine.storageStatus.saveFailure != nil)
        }
        try registry.register("there is room to save again") { world, _ in
            try world.dataSafety.setPermissions(0o700, of: world.dataSafety.folder)
            world.engine.retryStorage(isAppActive: true, isDeviceUnlocked: true)
        }
        try registry.register("the change is saved") { world, _ in
            #expect(world.engine.storageStatus.saveFailure == nil)
            let saved = try LocalFocusStore(fileURL: world.dataSafety.url).load()
            #expect(saved?.tasks == world.engine.tasks)
        }
    }
}
