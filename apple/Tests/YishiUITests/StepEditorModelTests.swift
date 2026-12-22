import Foundation
import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiUI

@Suite("Step editor navigation")
@MainActor
struct StepEditorModelTests {
    private let chapter = TaskStep(title: "Chapter", order: 0)

    private func makeModel() -> (StepEditorModel, section: TaskStep) {
        let section = TaskStep(title: "Section", order: 0, parentID: chapter.id)
        return (StepEditorModel(steps: [chapter, section]), section)
    }

    @Test func backButtonNamesTheParentPage() {
        let (model, section) = makeModel()
        model.open(chapter.id)
        #expect(model.parentTitle(ownerTitle: "Report") == "Report")
        model.open(section.id)
        #expect(model.parentTitle(ownerTitle: "Report") == "Chapter")
        model.goBack()
        #expect(model.path == [StepRoute(id: chapter.id)])
        model.goBack()
        model.goBack()
        #expect(model.path.isEmpty)
    }

    @Test func goingBackKeepsEditedTitlesNotesAndPendingSteps() {
        let (model, section) = makeModel()
        model.open(chapter.id)
        model.open(section.id)
        model.title(of: section.id).wrappedValue = "Renamed"
        model.notes(of: section.id).wrappedValue = "Remember this"
        model.newTitle(under: section.id).wrappedValue = "Child"
        model.goBack()
        model.goBack()
        let steps = model.committedSteps()
        #expect(steps.step(section.id)?.title == "Renamed")
        #expect(steps.step(section.id)?.notes == "Remember this")
        #expect(steps.children(of: section.id).map(\.title) == ["Child"])
    }

    @Test func clearingTheTitleOfAStepAddedInThisEditKeepsItAndItsChildren() throws {
        let model = StepEditorModel(steps: [])
        model.newTitle(under: nil).wrappedValue = "Appendix"
        model.addPendingTitle(under: nil)
        let added = try #require(model.steps.first)
        model.open(added.id)
        model.newTitle(under: added.id).wrappedValue = "Figures"
        model.addPendingTitle(under: added.id)

        // Saving while the cleared field still has focus keeps the step.
        model.title(of: added.id).wrappedValue = ""
        let saved = model.committedSteps()
        #expect(saved.step(added.id)?.title == "Appendix")
        #expect(saved.children(of: added.id).map(\.title) == ["Figures"])

        // Leaving the page restores the title on screen too.
        model.commitTitle(of: added.id)
        #expect(model.steps.step(added.id)?.title == "Appendix")
        model.title(of: added.id).wrappedValue = "Appendix A"
        model.commitTitle(of: added.id)
        model.title(of: added.id).wrappedValue = " "
        model.commitTitle(of: added.id)
        #expect(model.steps.step(added.id)?.title == "Appendix A")
    }

    @Test func checkingEveryStepAsksToCompleteOnlyWhenTheOwnerCanComplete() {
        let model = StepEditorModel(steps: [chapter])
        model.canCompleteOwner = false
        model.setDone(chapter.id, true)
        #expect(!model.confirmingCompletion)
        // Typing a title later must not bring the question back.
        model.canCompleteOwner = true
        #expect(!model.confirmingCompletion)

        model.setDone(chapter.id, false)
        model.setDone(chapter.id, true)
        #expect(model.confirmingCompletion)
    }

    @Test func deletingTheLastOpenStepAsksToCompleteLikeCheckingIt() {
        let outline = TaskStep(title: "Outline", isDone: true, order: 0)
        let polish = TaskStep(title: "Polish", order: 1)
        let model = StepEditorModel(steps: [outline, polish])
        model.delete(polish.id)
        #expect(model.confirmingCompletion)
        #expect(model.undo == nil)

        let untitled = StepEditorModel(steps: [outline, polish])
        untitled.canCompleteOwner = false
        untitled.delete(polish.id)
        #expect(!untitled.confirmingCompletion)
    }

    @Test func indentingACheckedStepIntoTheLastOpenStepAsksToComplete() {
        let draft = TaskStep(title: "Draft", order: 0)
        let appendix = TaskStep(title: "Appendix", isDone: true, order: 1)
        let model = StepEditorModel(steps: [draft, appendix])
        model.indent(appendix.id)
        #expect(model.steps.step(draft.id)?.isDone == true)
        #expect(model.confirmingCompletion)
    }

    @Test func anEditThatChangesTheStepsClearsTheUndoOfAnEarlierCheck() {
        let first = TaskStep(title: "A", order: 0)
        let second = TaskStep(title: "B", order: 1)
        let third = TaskStep(title: "C", order: 2)
        let child = TaskStep(title: "B1", order: 0, parentID: second.id)
        let model = StepEditorModel(steps: [first, second, third, child])
        model.setDone(second.id, true)
        #expect(model.undo != nil)
        model.indent(second.id)
        #expect(model.undo == nil)
        #expect(model.steps.step(first.id)?.isDone == true)

        // Adding, deleting and outdenting clear it too.
        let edits: [(StepEditorModel) -> Void] = [
            { $0.addPastedTitles("D", under: nil) },
            { $0.delete(third.id) },
            { $0.outdent(child.id) },
        ]
        for edit in edits {
            let other = StepEditorModel(steps: [first, second, third, child])
            other.setDone(second.id, true)
            #expect(other.undo != nil)
            edit(other)
            #expect(other.undo == nil)
        }
    }

    @Test func pagesPushForwardAndBackAndStayStillUnderReduceMotion() {
        #expect(StepEditorModel.pageEdge(from: 0, to: 1) == .trailing)
        #expect(StepEditorModel.pageEdge(from: 2, to: 1) == .leading)
        #expect(StepEditorModel.pageAnimation(reduceMotion: false) != nil)
        #expect(StepEditorModel.pageAnimation(reduceMotion: true) == nil)
    }
}
