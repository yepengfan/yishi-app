import Foundation
import Observation

/// Protects what a person typed into an open editor.
///
/// Everything that would take the person away from an editor goes through `leave`. An editor with changes
/// asks first, and after the answer the app goes on to where the person wanted to go.
@MainActor
@Observable
public final class UnsavedChanges {
    public enum Answer: Sendable {
        case save, discard, keepEditing
    }

    public struct Editor {
        let id: UUID
        /// A sheet covers the page, so it has to be gone before the app can show something else.
        let isSheet: Bool
        let save: () -> Void
        /// Closes the editor, unless the page already shows another one in its place.
        let close: () -> Void

        public init(id: UUID, isSheet: Bool, save: @escaping () -> Void, close: @escaping () -> Void) {
            self.id = id
            self.isSheet = isSheet
            self.save = save
            self.close = close
        }
    }

    private struct Opened {
        var editor: Editor
        var hasChanges = false
        var canSave = true
    }

    private var opened: [Opened] = []
    @ObservationIgnored private var destination: (() -> Void)?
    /// The sheet that has to disappear before the app goes on.
    @ObservationIgnored private var closingSheet: UUID?
    /// The editor that shows the question.
    public private(set) var askingEditor: UUID?

    public init() {}

    public var hasChanges: Bool { opened.contains(where: \.hasChanges) }
    /// False when the title is empty. The changes can then only be discarded.
    public var canSave: Bool { changedEditor?.canSave ?? true }

    private var changedEditor: Opened? { opened.last(where: \.hasChanges) }

    public func open(_ editor: Editor) {
        if let index = opened.firstIndex(where: { $0.editor.id == editor.id }) {
            opened[index].editor = editor
        } else {
            opened.append(Opened(editor: editor))
        }
    }

    public func update(_ id: UUID, hasChanges: Bool, canSave: Bool) {
        guard let index = opened.firstIndex(where: { $0.editor.id == id }) else { return }
        opened[index].hasChanges = hasChanges
        opened[index].canSave = canSave
    }

    /// The editor is no longer on screen.
    public func closed(_ id: UUID) {
        opened.removeAll { $0.editor.id == id }
        if askingEditor == id { askingEditor = nil }
        guard closingSheet == id else { return }
        closingSheet = nil
        goOn()
    }

    public func leave(_ go: @escaping () -> Void) {
        destination = go
        goOn()
    }

    /// Asks in the editor itself, for its Cancel button.
    public func cancel(_ id: UUID) {
        guard let editor = opened.first(where: { $0.editor.id == id }) else { return }
        destination = nil
        if editor.hasChanges { askingEditor = id } else { editor.editor.close() }
    }

    public func answer(_ answer: Answer) {
        askingEditor = nil
        guard answer != .keepEditing, let changed = changedEditor, answer != .save || changed.canSave else {
            destination = nil
            return
        }
        update(changed.editor.id, hasChanges: false, canSave: true)
        if answer == .save { changed.editor.save() }
        if changed.editor.isSheet { closingSheet = changed.editor.id }
        // An editor beside the page closes last. Closing the Mac's inspector first would also close what opens in it.
        if closingSheet == nil { goOn() }
        changed.editor.close()
    }

    private func goOn() {
        guard closingSheet == nil, let destination else { return }
        if let changed = changedEditor {
            askingEditor = changed.editor.id
        } else if let sheet = opened.last(where: \.editor.isSheet) {
            closingSheet = sheet.editor.id
            sheet.editor.close()
        } else {
            self.destination = nil
            destination()
        }
    }
}
