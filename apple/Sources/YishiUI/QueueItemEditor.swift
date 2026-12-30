import SwiftUI
import YishiCore

struct QueueItemSelection: Identifiable {
    let queueID: UUID
    let item: QueueItem
    var id: UUID { item.id }
}

struct QueueItemEditor: View {
    @Environment(UnsavedChanges.self) private var unsavedChanges: UnsavedChanges?
    @Environment(TouchFeedback.self) private var touchFeedback: TouchFeedback?
    let engine: PomodoroEngine
    let selection: QueueItemSelection
    let embedded: Bool
    let onClose: () -> Void
    /// The item as it was when the editor opened. Save compares with it, so only edited fields are written.
    @State private var openedItem: QueueItem
    @State private var editorID = UUID()
    @State private var timeQuestion = RecordedTimeQuestion()
    /// What the form held when it opened. A form that holds the same again has no changes.
    @State private var openedDraft: QueueItemDraft?
    @State private var title: String
    @State private var notes: String
    @State private var stepModel: StepEditorModel

    init(engine: PomodoroEngine, selection: QueueItemSelection, embedded: Bool, onClose: @escaping () -> Void) {
        self.engine = engine
        self.selection = selection
        self.embedded = embedded
        self.onClose = onClose
        _openedItem = State(initialValue: selection.item)
        _title = State(initialValue: selection.item.title)
        _notes = State(initialValue: selection.item.notes ?? "")
        _stepModel = State(initialValue: StepEditorModel(steps: selection.item.steps))
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var draft: QueueItemDraft { QueueItemDraft(title: title, notes: notes, steps: stepModel.committedSteps()) }

    var body: some View {
        let draft = draft
        editor
            .onAppear { openedDraft = openedDraft ?? draft }
            .modifier(ProtectsUnsavedChanges(
                id: editorID, isSheet: !embedded, hasChanges: openedDraft.map { $0 != draft } ?? false,
                question: LeaveEditorQuestion(canSave: !trimmedTitle.isEmpty),
                save: { store() }, close: onClose
            ))
            .asksRecordedTime(timeQuestion, engine: engine)
    }

    @ViewBuilder private var editor: some View {
        if embedded {
            stepNavigation { form }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    EditorActionBar { cancel } save: { save }
                }
        } else {
            #if os(macOS)
            NavigationStack { sheetChrome(stepNavigation { form }) }
            #else
            stepNavigation { sheetChrome(form) }
            #endif
        }
    }

    private func sheetChrome(_ content: some View) -> some View {
        content
            .navigationTitle(String(localized: "Queue Item Details", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancel }
                ToolbarItem(placement: .confirmationAction) { save }
            }
    }

    private func stepNavigation(@ViewBuilder _ content: () -> some View) -> some View {
        StepEditorNavigation(
            model: stepModel, ownerTitle: trimmedTitle,
            completeLabel: String(localized: "Complete Item", bundle: .module),
            canComplete: !selection.item.isCompleted && !trimmedTitle.isEmpty,
            onComplete: {
                timeQuestion.ask(engine, ending: .queueItem(queueID: selection.queueID, itemID: selection.item.id)) {
                    submit(completing: true)
                }
            },
            content: content
        )
    }

    private var form: some View {
        Form {
            Section {
                TextField(
                    String(localized: "Title", bundle: .module),
                    text: $title,
                    prompt: Text("Title", bundle: .module)
                )
                .labelsHidden()
                .accessibilityIdentifier("queue-item-title")
                TextField(
                    String(localized: "Notes", bundle: .module),
                    text: $notes,
                    prompt: Text("Notes", bundle: .module),
                    axis: .vertical
                )
                .labelsHidden()
                .lineLimit(3...8)
                .accessibilityIdentifier("queue-item-notes")
            }
            TaskStepsSection(model: stepModel, parentID: nil)
        }
        .formStyle(.grouped)
    }

    private var cancel: some View {
        Button(String(localized: "Cancel", bundle: .module)) {
            if let unsavedChanges { unsavedChanges.cancel(editorID) } else { onClose() }
        }
            .accessibilityIdentifier("queue-item-cancel")
    }

    private var save: some View {
        Button(String(localized: "Save", bundle: .module)) { submit(completing: false) }
        .disabled(trimmedTitle.isEmpty)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("queue-item-save")
    }

    private func submit(completing: Bool) {
        guard !trimmedTitle.isEmpty else { return }
        store(completing: completing)
        onClose()
    }

    private func store(completing: Bool = false) {
        engine.updateQueueItem(in: selection.queueID, from: openedItem, to: draft)
        guard completing else { return }
        touchFeedback.press(engine) {
            engine.completeWithDoneSteps(.queueItem(queueID: selection.queueID, itemID: selection.item.id))
        }
    }
}
