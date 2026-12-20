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

    @Test func pagesPushForwardAndBackAndStayStillUnderReduceMotion() {
        #expect(StepEditorModel.pageEdge(from: 0, to: 1) == .trailing)
        #expect(StepEditorModel.pageEdge(from: 2, to: 1) == .leading)
        #expect(StepEditorModel.pageAnimation(reduceMotion: false) != nil)
        #expect(StepEditorModel.pageAnimation(reduceMotion: true) == nil)
    }
}
