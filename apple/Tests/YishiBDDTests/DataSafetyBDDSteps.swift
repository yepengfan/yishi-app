import Foundation
import Testing
@testable import YishiCore

/// A real data file in a folder of its own.
@MainActor
final class DataSafetyBDDWorld {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    var original = Data()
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
