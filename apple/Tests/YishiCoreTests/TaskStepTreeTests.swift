import Foundation
import Testing
@testable import YishiCore

/// Tree rules for nested steps: each step can hold notes and its own child steps.
struct TaskStepTreeTests {
    /// Chapter 5 has 5.1 done, 5.2 open with notes, and 5.3 open. Chapters 1 and 6 bracket it.
    private struct Book {
        let one = TaskStep(title: "Chapter 1", isDone: true, order: 0)
        let five = TaskStep(title: "Chapter 5", order: 1)
        let six = TaskStep(title: "Chapter 6", order: 2)
        let first: TaskStep
        let second: TaskStep
        let third: TaskStep

        init() {
            first = TaskStep(title: "5.1", isDone: true, order: 0, parentID: five.id)
            second = TaskStep(title: "5.2", order: 1, notes: "Read your own writes", parentID: five.id)
            third = TaskStep(title: "5.3", order: 2, parentID: five.id)
        }

        var steps: [TaskStep] { [one, five, six, first, second, third].orderedSteps() }
    }

    @Test func currentStepIsTheDeepestFirstUncheckedStep() {
        let book = Book()
        #expect(book.steps.currentStep?.id == book.second.id)
        #expect(book.steps.ancestors(of: book.second.id).map(\.title) == ["Chapter 5"])
        #expect(book.steps.topLevelProgress == StepProgress(done: 1, total: 3))
        #expect(book.steps.children(of: book.five.id).map(\.title) == ["5.1", "5.2", "5.3"])
    }

    @Test func aStepWhoseChildrenAreAllCheckedIsItselfTheCurrentStep() {
        var steps = Book().steps
        for index in steps.indices where steps[index].parentID != nil { steps[index].isDone = true }
        #expect(steps.currentStep?.title == "Chapter 5")
    }

    @Test func checkingTheLastOpenChildChecksItsParent() throws {
        let book = Book()
        var steps = book.steps
        let secondResult = steps.checkStep(book.second.id)
        let second = try #require(secondResult)
        #expect(second.autoCheckedAncestorID == nil)
        let thirdResult = steps.checkStep(book.third.id)
        let third = try #require(thirdResult)
        #expect(third.autoCheckedAncestorID == book.five.id)
        #expect(Set(third.changedIDs) == [book.third.id, book.five.id])
        #expect(steps.step(book.five.id)?.isDone == true)
        #expect(steps.currentStep?.id == book.six.id)
    }

    @Test func autoCheckBubblesThroughEveryCompletedLevel() throws {
        let root = TaskStep(title: "Root", order: 0)
        let middle = TaskStep(title: "Middle", order: 0, parentID: root.id)
        let leaf = TaskStep(title: "Leaf", order: 0, parentID: middle.id)
        var steps = [root, middle, leaf]
        let changeResult = steps.checkStep(leaf.id)
        let change = try #require(changeResult)
        #expect(change.autoCheckedAncestorID == root.id)
        #expect(steps.allSatisfy { $0.isDone })
        #expect(steps.hasDoneAllTopLevelSteps)
    }

    @Test func checkingAStepWithOpenChildrenChecksAllItsDescendants() throws {
        let book = Book()
        var steps = book.steps
        let grandchild = TaskStep(title: "Example", order: 0, parentID: book.second.id)
        steps.append(grandchild)
        let changeResult = steps.checkStep(book.five.id)
        let change = try #require(changeResult)
        #expect(change.checkedDescendants)
        #expect(Set(change.changedIDs) == [book.five.id, book.second.id, book.third.id, grandchild.id])
        #expect(steps.descendantIDs(of: book.five.id).allSatisfy { steps.step($0)?.isDone == true })
    }

    @Test func revertingACheckRestoresOnlyTheStepsItChanged() throws {
        let book = Book()
        var steps = book.steps
        let changeResult = steps.checkStep(book.five.id)
        let change = try #require(changeResult)
        steps.revertCheck(change)
        #expect(steps == book.steps)
    }

    @Test func uncheckingAStepUnchecksItsCheckedAncestors() throws {
        let book = Book()
        var steps = book.steps
        let checked = steps.checkStep(book.five.id)
        #expect(checked != nil)
        steps.uncheckStep(book.third.id)
        #expect(steps.step(book.third.id)?.isDone == false)
        #expect(steps.step(book.five.id)?.isDone == false)
        #expect(steps.step(book.second.id)?.isDone == true)
        #expect(steps.currentStep?.id == book.third.id)
    }

    @Test func deletingAStepDeletesItsDescendants() {
        let book = Book()
        var steps = book.steps
        steps.append(TaskStep(title: "Example", order: 0, parentID: book.second.id))
        steps.deleteStep(book.five.id)
        #expect(steps.map(\.title) == ["Chapter 1", "Chapter 6"])
        var renamed = book.steps
        renamed.editStepTitle(book.five.id, title: "  ")
        #expect(renamed.map(\.title) == ["Chapter 1", "Chapter 6"])
    }

    @Test func addingAndMovingStaysWithinOneLevel() {
        let book = Book()
        var steps = book.steps
        steps.appendStepTitles(TaskStep.pastedTitles("- 5.4\n- 5.5"), under: book.five.id)
        #expect(steps.children(of: book.five.id).map(\.title) == ["5.1", "5.2", "5.3", "5.4", "5.5"])
        steps.moveSteps(from: IndexSet(integer: 4), to: 0, under: book.five.id)
        #expect(steps.children(of: book.five.id).map(\.title) == ["5.5", "5.1", "5.2", "5.3", "5.4"])
        #expect(steps.topLevelSteps.map(\.title) == ["Chapter 1", "Chapter 5", "Chapter 6"])
    }

    @Test func indentingAndOutdentingMoveAStepOneLevel() throws {
        let book = Book()
        var steps = book.steps
        let indentedSix = steps.indentStep(book.six.id)
        #expect(indentedSix)
        #expect(steps.children(of: book.five.id).last?.id == book.six.id)
        let indentedFirst = steps.indentStep(book.first.id)
        #expect(!indentedFirst)
        let outdentedSecond = steps.outdentStep(book.second.id)
        #expect(outdentedSecond)
        #expect(steps.topLevelSteps.map(\.title) == ["Chapter 1", "Chapter 5", "5.2"])
        #expect(steps.children(of: book.five.id).map(\.title) == ["5.1", "5.3", "Chapter 6"])
        let outdentedTop = steps.outdentStep(book.one.id)
        #expect(!outdentedTop)
    }

    @Test func addingAStepUnderACheckedStepReopensItAndItsCheckedAncestors() throws {
        let book = Book()
        var steps = book.steps
        let checked = steps.checkStep(book.five.id)
        #expect(checked != nil)
        steps.appendStepTitles(["Example"], under: book.second.id)
        let example = try #require(steps.children(of: book.second.id).first)
        #expect(!example.isDone)
        #expect(steps.step(book.second.id)?.isDone == false)
        #expect(steps.step(book.five.id)?.isDone == false)
        #expect(steps.step(book.third.id)?.isDone == true)
        #expect(steps.currentStep?.id == example.id)
        #expect(steps.topLevelProgress == StepProgress(done: 1, total: 3))

        var blank = book.steps
        _ = blank.checkStep(book.five.id)
        blank.appendStepTitles(["  "], under: book.second.id)
        #expect(blank.step(book.five.id)?.isDone == true)
    }

    @Test func indentingAnOpenStepUnderACheckedStepReopensIt() {
        let book = Book()
        var steps = book.steps
        let indentedFive = steps.indentStep(book.five.id)
        #expect(indentedFive)
        #expect(steps.step(book.one.id)?.isDone == false)
        #expect(steps.currentStep?.id == book.second.id)

        // A checked step can move under a checked step without reopening it.
        var done = book.steps
        _ = done.checkStep(book.five.id)
        let indentedDone = done.indentStep(book.five.id)
        #expect(indentedDone)
        #expect(done.step(book.one.id)?.isDone == true)
    }

    /// Root > Middle > (Done, Open): every level stays open only because of "Open".
    private struct Chain {
        let root = TaskStep(title: "Root", order: 0)
        let middle: TaskStep
        let open: TaskStep
        let steps: [TaskStep]

        init() {
            middle = TaskStep(title: "Middle", order: 0, parentID: root.id)
            open = TaskStep(title: "Open", order: 1, parentID: middle.id)
            steps = [root, middle, TaskStep(title: "Done", isDone: true, order: 0, parentID: middle.id), open]
        }
    }

    @Test func deletingTheLastOpenChildChecksItsParentUpTheChain() {
        let chain = Chain()
        var steps = chain.steps
        steps.deleteStep(chain.open.id)
        #expect(steps.step(chain.middle.id)?.isDone == true)
        #expect(steps.step(chain.root.id)?.isDone == true)
        #expect(steps.hasDoneAllTopLevelSteps)
    }

    @Test func outdentingTheLastOpenChildChecksItsParent() {
        let chain = Chain()
        var steps = chain.steps
        let outdented = steps.outdentStep(chain.open.id)
        #expect(outdented)
        #expect(steps.step(chain.middle.id)?.isDone == true)
        // The moved step is now an open child of Root, so Root stays open.
        #expect(steps.step(chain.root.id)?.isDone == false)
        #expect(steps.currentStep?.id == chain.open.id)
    }

    @Test func indentingACheckedStepUnderAnOpenStepWithoutChildrenChecksIt() {
        let draft = TaskStep(title: "Draft", order: 0)
        let appendix = TaskStep(title: "Appendix", isDone: true, order: 1)
        var steps = [draft, appendix]
        let indented = steps.indentStep(appendix.id)
        #expect(indented)
        #expect(steps.step(draft.id)?.isDone == true)
        #expect(steps.hasDoneAllTopLevelSteps)
    }

    @Test func aStepLeftWithoutChildrenKeepsItsCheckAndReorderingChangesNoChecks() {
        let open = TaskStep(title: "Open parent", order: 0)
        let checked = TaskStep(title: "Checked parent", isDone: true, order: 1)
        var steps = [
            open, checked,
            TaskStep(title: "Only open child", order: 0, parentID: open.id),
            TaskStep(title: "Only checked child", isDone: true, order: 0, parentID: checked.id),
        ]
        for child in steps.filter({ $0.parentID != nil }) { steps.deleteStep(child.id) }
        #expect(steps.step(open.id)?.isDone == false)
        #expect(steps.step(checked.id)?.isDone == true)

        let book = Book()
        var reordered = book.steps
        reordered.moveSteps(from: IndexSet(integer: 2), to: 0, under: book.five.id)
        #expect(reordered.children(of: book.five.id).map(\.title) == ["5.3", "5.1", "5.2"])
        #expect(book.steps.allSatisfy { reordered.step($0.id)?.isDone == $0.isDone })
    }

    /// Every step with child steps is checked exactly when all of them are.
    private func followsCheckRule(_ steps: [TaskStep]) -> Bool {
        steps.allSatisfy { step in
            let children = steps.children(of: step.id)
            return children.isEmpty || step.isDone == children.allSatisfy(\.isDone)
        }
    }

    @Test func revertingACheckAfterTheStepsMovedKeepsTheCheckRule() throws {
        let first = TaskStep(title: "A", order: 0)
        let second = TaskStep(title: "B", order: 1)
        let third = TaskStep(title: "C", order: 2)
        var steps = [
            first, second, third,
            TaskStep(title: "B1", order: 0, parentID: second.id), TaskStep(title: "B2", order: 1, parentID: second.id),
        ]
        let checked = steps.checkStep(second.id)
        let change = try #require(checked)
        let indented = steps.indentStep(second.id)
        #expect(indented)
        #expect(steps.step(first.id)?.isDone == true)
        steps.revertCheck(change)
        #expect(steps.step(second.id)?.isDone == false)
        #expect(steps.step(first.id)?.isDone == false)
        #expect(followsCheckRule(steps))

        // A step that gained a checked child after the check stays checked when the check is undone.
        let draft = TaskStep(title: "Draft", order: 0)
        let appendix = TaskStep(title: "Appendix", isDone: true, order: 1)
        var moved = [draft, appendix]
        let draftChecked = moved.checkStep(draft.id)
        let draftCheck = try #require(draftChecked)
        _ = moved.indentStep(appendix.id)
        moved.revertCheck(draftCheck)
        #expect(followsCheckRule(moved))
    }

    @Test func detachedStepsAreHiddenAndCyclesAreBrokenDeterministically() {
        let missingParent = TaskStep(title: "Orphan", order: 0, parentID: UUID())
        let first = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()
        let second = UUID(uuidString: "00000000-0000-0000-0000-000000000002") ?? UUID()
        let loop = [
            TaskStep(id: first, title: "A", order: 0, parentID: second),
            TaskStep(id: second, title: "B", order: 0, parentID: first)
        ]
        let attached = ([missingParent] + loop).attachedSteps()
        #expect(attached.map(\.title) == ["A", "B"])
        #expect(attached.first?.parentID == nil)
        #expect(attached.last?.parentID == first)
    }

    @Test func legacyStepsDecodeAsTopLevelStepsWithoutNotes() throws {
        let payload = #"{"id":"0749936D-0286-4EC1-8CC3-A3F1239A052E","title":"Draft","isDone":true,"order":2}"#
        let step = try JSONDecoder().decode(TaskStep.self, from: Data(payload.utf8))
        #expect(step == TaskStep(
            id: try #require(UUID(uuidString: "0749936D-0286-4EC1-8CC3-A3F1239A052E")),
            title: "Draft", isDone: true, order: 2
        ))
        #expect(step.notes.isEmpty)
        #expect(step.parentID == nil)
        let encoded = try #require(String(data: JSONEncoder().encode(step), encoding: .utf8))
        #expect(!encoded.contains("notes"))
        #expect(!encoded.contains("parentID"))
    }

    @Test func editorMergeKeepsConcurrentNotesAndDropsChildrenOfRemovedSteps() throws {
        let book = Book()
        let original = book.steps
        var edited = original
        edited.deleteStep(book.five.id)
        var synced = original
        let child = TaskStep(title: "Synced child", order: 0, parentID: book.third.id)
        synced.append(child)
        let index = try #require(synced.firstIndex { $0.id == book.one.id })
        synced[index].notes = "Synced notes"
        let merged = synced.applyingStepEdits(from: original, to: edited)
        #expect(merged.map(\.title) == ["Chapter 1", "Chapter 6"])
        #expect(merged.first?.notes == "Synced notes")
    }
}
