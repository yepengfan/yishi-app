import Foundation
import Testing
@testable import YishiCore

@MainActor
struct TaskStepTests {
    @Test func legacyStoreLoadsWithoutChecklist() throws {
        let payload = """
        {"tasks":[{"id":"0749936D-0286-4EC1-8CC3-A3F1239A052E","title":"Legacy","createdAt":1}]}
        """
        let snapshot = try JSONDecoder().decode(FocusStoreSnapshot.self, from: Data(payload.utf8))
        #expect(snapshot.tasks.first?.steps == [])
        #expect(snapshot.tasks.first?.nextStep == nil)
    }

    @Test func editorPreservesOtherStepEditsSyncedWhileOpen() throws {
        let engine = PomodoroEngine(clock: ManualFocusClock(initialDate: .distantPast), store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Report", steps: [
            TaskStep(title: "Review", order: 0), TaskStep(title: "Draft", order: 1)
        ]))
        var edited = task.steps
        edited[1].title = "Write"
        _ = engine.checkStep(task.steps[0].id, in: .task(task.id), offersUndo: false)
        let synced = try #require(engine.tasks.first)
        let merged = synced.steps.applyingStepEdits(from: task.steps, to: edited)
        engine.updateTask(
            task.id, title: task.title, importanceScore: task.importanceScore, deadline: nil,
            userOverrideMinutes: nil, steps: merged
        )
        #expect(engine.tasks[0].doneStepCount == 1)
        #expect(engine.tasks[0].nextStep?.title == "Write")
    }

    @Test func expiredUndoLeavesStepCheckedAndSessionActive() throws {
        let clock = ManualFocusClock(initialDate: .distantPast)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let task = try #require(engine.addTask(title: "Report", steps: [TaskStep(title: "Draft", order: 0)]))
        engine.launchFocus(on: task.id)
        #expect(engine.checkStep(task.steps[0].id, in: .task(task.id), offersUndo: true))
        clock.advance(by: 4)
        engine.undoTaskStepCheck()
        #expect(engine.tasks[0].doneStepCount == 1)
        #expect(engine.activeSession?.taskID == task.id)
        #expect(engine.sessions.isEmpty)
    }

    @Test func pasteStripsBulletPrefixesAndIgnoresEmptyLines() {
        #expect(TaskStep.pastedTitles(" - Research\r\n\t* Outline\n• Draft\n10. Publish\n\n2. \n2026 goals") ==
            ["Research", "Outline", "Draft", "Publish", "2026 goals"])
    }
}
