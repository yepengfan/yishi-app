import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("Leaving an editor")
final class UnsavedChangesTests {
    private let unsaved = UnsavedChanges()
    private var log: [String] = []

    private func open(_ name: String, isSheet: Bool = false, hasChanges: Bool, canSave: Bool = true) -> UUID {
        let id = UUID()
        unsaved.open(.init(id: id, isSheet: isSheet) { [weak self] in
            self?.log.append("save \(name)")
        } close: { [weak self] in
            self?.log.append("close \(name)")
        })
        unsaved.update(id, hasChanges: hasChanges, canSave: canSave)
        return id
    }

    private func leave() { unsaved.leave { [weak self] in self?.log.append("go") } }

    @Test func withoutChangesNothingIsAsked() {
        leave()
        _ = open("task", hasChanges: false)
        leave()
        #expect(log == ["go", "go"])
        #expect(unsaved.askingEditor == nil)
    }

    @Test(arguments: [
        (UnsavedChanges.Answer.save, ["save task", "go", "close task"]), (.discard, ["go", "close task"]), (.keepEditing, [])
    ])
    func theAnswerDecides(answer: UnsavedChanges.Answer, expected: [String]) {
        let id = open("task", hasChanges: true)
        leave()
        #expect(log.isEmpty)
        #expect(unsaved.askingEditor == id)
        unsaved.answer(answer)
        #expect(log == expected)
        #expect(unsaved.askingEditor == nil)
        #expect(unsaved.hasChanges == (answer == .keepEditing))
    }

    @Test func anEmptyTitleCannotBeSaved() {
        _ = open("task", hasChanges: true, canSave: false)
        leave()
        #expect(!unsaved.canSave)
        unsaved.answer(.save)
        #expect(log.isEmpty)
        #expect(unsaved.hasChanges)
    }

    @Test func theAppGoesOnOnceASheetIsGone() {
        let id = open("sheet", isSheet: true, hasChanges: true)
        leave()
        unsaved.answer(.discard)
        #expect(log == ["close sheet"])
        unsaved.closed(id)
        #expect(log == ["close sheet", "go"])
    }

    @Test func aSheetWithoutChangesClosesAtOnce() {
        let id = open("sheet", isSheet: true, hasChanges: false)
        leave()
        unsaved.closed(id)
        #expect(log == ["close sheet", "go"])
    }

    @Test func everyChangedEditorIsAsked() {
        let task = open("task", hasChanges: true)
        let sheet = open("sheet", isSheet: true, hasChanges: true)
        leave()
        #expect(unsaved.askingEditor == sheet)
        unsaved.answer(.save)
        unsaved.closed(sheet)
        #expect(unsaved.askingEditor == task)
        unsaved.answer(.discard)
        #expect(log == ["save sheet", "close sheet", "go", "close task"])
    }

    @Test func cancelClosesOrAsks() {
        let id = open("task", hasChanges: false)
        unsaved.cancel(id)
        #expect(log == ["close task"])
        unsaved.update(id, hasChanges: true, canSave: true)
        unsaved.cancel(id)
        #expect(unsaved.askingEditor == id)
        unsaved.answer(.discard)
        #expect(log == ["close task", "close task"])
    }

    @Test func keepEditingForgetsTheDestination() {
        let id = open("task", hasChanges: true)
        leave()
        unsaved.answer(.keepEditing)
        unsaved.closed(id)
        #expect(log.isEmpty)
    }
}
