import SwiftUI
import YishiCore

/// The button of an alert or a confirmation dialog that throws something away.
///
/// In dark mode macOS draws a destructive one as red text on a dark red fill, at a contrast below 2 to 1, so a Mac
/// gets a plain button. Command-D, the usual key for it, also keeps macOS from giving the plain button the Return key.
@MainActor
func discardingButton(_ title: String, action: @escaping () -> Void) -> some View {
    #if os(macOS)
    Button(title, action: action).keyboardShortcut("d", modifiers: .command)
    #else
    Button(title, role: .destructive, action: action)
    #endif
}

/// The question before unsaved changes are lost. iPhone and Mac, a task and a queue item share it.
struct LeaveEditorQuestion {
    let canSave: Bool
    var isNewTask = false

    var title: Text {
        isNewTask ? Text("Add this task?", bundle: .module) : Text("Save your changes?", bundle: .module)
    }

    var message: Text {
        switch (canSave, isNewTask) {
        case (true, false): Text("If you don't save, your changes will be lost.", bundle: .module)
        case (true, true): Text("If you don't add it, what you wrote will be lost.", bundle: .module)
        case (false, false): Text("The title is empty, so this can't be saved.", bundle: .module)
        case (false, true): Text("The title is empty, so this can't be added.", bundle: .module)
        }
    }

    private var saveTitle: String {
        isNewTask ? String(localized: "Add", bundle: .module) : String(localized: "Save", bundle: .module)
    }

    private var discardTitle: String {
        isNewTask ? String(localized: "Discard", bundle: .module) : String(localized: "Discard Changes", bundle: .module)
    }

    @MainActor @ViewBuilder
    func buttons(answer: @escaping (UnsavedChanges.Answer) -> Void) -> some View {
        if canSave {
            Button(saveTitle) { answer(.save) }
                #if os(macOS)
                // An iPhone draws the default button with black text on the app's tint, which is hard to read.
                .keyboardShortcut(.defaultAction)
                #endif
                .accessibilityIdentifier("leave-editor-save")
        }
        discardingButton(discardTitle) { answer(.discard) }
            .accessibilityIdentifier("leave-editor-discard")
        Button(String(localized: "Keep Editing", bundle: .module), role: .cancel) { answer(.keepEditing) }
            .accessibilityIdentifier("leave-editor-keep")
    }
}

extension UnsavedChanges? {
    @MainActor
    func leave(_ go: @escaping () -> Void) {
        if let self { self.leave(go) } else { go() }
    }
}

/// Registers an open editor, and asks in it before its changes are lost.
struct ProtectsUnsavedChanges: ViewModifier {
    @Environment(UnsavedChanges.self) private var unsaved: UnsavedChanges?
    let id: UUID
    let isSheet: Bool
    let hasChanges: Bool
    let question: LeaveEditorQuestion
    let save: () -> Void
    let close: () -> Void

    private struct Changes: Equatable {
        let hasChanges: Bool
        let canSave: Bool
    }

    func body(content: Content) -> some View {
        content
            .onAppear { unsaved?.open(.init(id: id, isSheet: isSheet, save: save, close: close)) }
            .onChange(of: Changes(hasChanges: hasChanges, canSave: question.canSave), initial: true) { _, changes in
                unsaved?.update(id, hasChanges: changes.hasChanges, canSave: changes.canSave)
            }
            .onDisappear { unsaved?.closed(id) }
            .alert(question.title, isPresented: isAsking) {
                question.buttons { unsaved?.answer($0) }
            } message: {
                question.message
            }
            #if os(iOS)
            .onSheetPullDown(isPrevented: isSheet && hasChanges && unsaved != nil) { unsaved?.cancel(id) }
            #endif
    }

    private var isAsking: Binding<Bool> {
        Binding { unsaved?.askingEditor == id } set: { isPresented in
            if !isPresented, unsaved?.askingEditor == id { unsaved?.answer(.keepEditing) }
        }
    }
}
