#if os(macOS)
import Foundation
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct MenuBarStruckRowsTests {
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
    private let engine: PomodoroEngine
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }

    init() {
        engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        for hour in 1...3 {
            _ = engine.addTask(title: "Task \(hour)", deadline: clock.now().addingTimeInterval(Double(hour) * 3600))
        }
    }

    private var remaining: [MenuBarDueTask] { engine.menuBarTaskSelection(calendar: calendar).remaining }

    @Test("A completed row stays struck in its place until it leaves")
    func completedRowKeepsItsPlace() throws {
        var struck = MenuBarStruckRows()
        let entry = try #require(remaining.first)
        _ = engine.completeTask(entry.task.id)
        struck.add(entry, at: 0)

        let rows = struck.rows(with: remaining, tasks: engine.tasks)
        #expect(rows.map(\.task.title) == ["Task 2", "Task 3"])
        #expect(struck.contains(entry.task.id, tasks: engine.tasks))

        struck.remove(entry.task.id)
        #expect(struck.rows(with: remaining, tasks: engine.tasks).map(\.task.title) == ["Task 3"])
    }

    @Test("Undo makes the row normal at once, also when its task moves to the next card")
    func undoEndsTheStruckRow() throws {
        var struck = MenuBarStruckRows()
        let entry = try #require(remaining.first)
        _ = engine.completeTask(entry.task.id)
        struck.add(entry, at: 0)
        #expect(engine.undoTaskCompletion() != nil)

        #expect(!struck.contains(entry.task.id, tasks: engine.tasks))
        #expect(struck.rows(with: remaining, tasks: engine.tasks).map(\.task.title) == ["Task 2", "Task 3"])

        let others = engine.menuBarDueTasks(calendar: calendar).map(\.task.id).filter { $0 != entry.task.id }
        #expect(engine.setTodayTaskOrder([entry.task.id] + others, calendar: calendar))
        #expect(engine.menuBarTaskSelection(calendar: calendar).next?.task.id == entry.task.id)
        #expect(!struck.rows(with: remaining, tasks: engine.tasks).map(\.task.id).contains(entry.task.id))
    }
}
#endif
