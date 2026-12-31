import SwiftUI
import YishiCore

/// The full form of a task, with the menus of the small New Task sheet under the title.
///
/// The app works out the urgency from the date and the estimate, so the form does not ask for it.
public struct NewTaskSheet: View {
    @Environment(TimerQuestions.self) private var questions: TimerQuestions?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?
    @Environment(UnsavedChanges.self) private var unsavedChanges: UnsavedChanges?
    @Environment(TouchFeedback.self) private var touchFeedback: TouchFeedback?

    private let engine: PomodoroEngine
    private let editingTask: TaskItem?
    private let embedded: Bool
    private let onClose: (() -> Void)?
    private let onSaved: ((UUID) -> Void)?

    @State private var title: String
    @State private var notes: String
    @State private var stepModel: StepEditorModel
    /// The task as it was when the form opened. Save compares with it, so only edited fields are written.
    @State private var openedTask: TaskItem?
    @State private var editorID = UUID()
    /// What the form held when it opened. A form that holds the same again has no changes.
    @State private var openedDraft: TaskDraft?
    @State private var confirmingRecurringDeletion = false
    @State private var importanceScore: Double
    @State private var timing: TaskTiming
    @State private var estimate: EstimateChoice
    @FocusState private var titleFocused: Bool

    public init(
        engine: PomodoroEngine,
        editingTask: TaskItem? = nil,
        startingWith quickAdd: QuickAddDraft? = nil,
        embedded: Bool = false,
        onClose: (() -> Void)? = nil,
        onSaved: ((UUID) -> Void)? = nil
    ) {
        self.engine = engine
        self.editingTask = editingTask
        self.onSaved = onSaved
        self.embedded = embedded
        self.onClose = onClose

        _notes = State(initialValue: editingTask?.notes ?? "")
        _stepModel = State(initialValue: StepEditorModel(steps: editingTask?.steps ?? []))
        _openedTask = State(initialValue: editingTask)
        _title = State(initialValue: editingTask?.title ?? quickAdd?.title ?? "")
        _importanceScore = State(
            initialValue: editingTask?.importanceScore ?? quickAdd?.importanceScore ?? TaskImportancePreset.important.score
        )
        _estimate = State(initialValue: EstimateChoice(minutes: editingTask?.userOverrideMinutes ?? quickAdd?.minutes))
        _timing = State(initialValue: editingTask.map { TaskTiming($0, calendar: .current) }
            ?? TaskTiming(quickAdd?.due ?? DueChoice()))
        // Nothing is saved yet, so leaving has to ask about what the small sheet already held.
        _openedDraft = State(initialValue: quickAdd == nil ? nil : .empty)
    }

    private var trimmedTitle: String {
        TaskDraft.singleLine(title)
    }

    private var automaticMinutes: Int {
        let draft = TaskItem(
            id: editingTask?.id ?? UUID(uuidString: "ffffffff-ffff-ffff-ffff-ffffffffffff") ?? UUID(),
            title: trimmedTitle.isEmpty ? String(localized: "New Task", bundle: .module) : trimmedTitle,
            estimatedPomodoros: editingTask?.estimatedPomodoros,
            importanceScore: importanceScore,
            deadline: timing.due.deadline(calendar: calendar),
            isDueAllDay: timing.due.isAllDay,
            userOverrideMinutes: nil,
            createdAt: editingTask?.createdAt ?? engine.currentDate
        )
        return DurationEstimator.estimate(
            for: draft,
            allTasks: engine.tasks,
            sessions: engine.sessions
        ).activeEstimateMinutes
    }

    private var draft: TaskDraft {
        TaskDraft(
            title: trimmedTitle, importanceScore: importanceScore, deadline: timing.due.deadline(calendar: calendar),
            isDueAllDay: timing.due.isAllDay, reminder: timing.reminder, userOverrideMinutes: estimate.minutes, notes: notes,
            repeatRule: timing.repeatRule, steps: stepModel.committedSteps()
        )
    }

    private var saveTitle: String {
        editingTask == nil ? String(localized: "Add", bundle: .module) : String(localized: "Save", bundle: .module)
    }

    public var body: some View {
        let draft = draft
        editor
            .onAppear { openedDraft = openedDraft ?? draft }
            .modifier(ProtectsUnsavedChanges(
                id: editorID, isSheet: !embedded, hasChanges: openedDraft.map { $0 != draft } ?? false,
                question: LeaveEditorQuestion(canSave: !trimmedTitle.isEmpty, isNewTask: editingTask == nil),
                save: { store() }, close: close
            ))
    }

    @ViewBuilder private var editor: some View {
        if embedded {
            stepNavigation { form }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    EditorActionBar { cancelButton } save: { saveButton }
                }
        } else {
            #if os(macOS)
            NavigationStack { sheetChrome(stepNavigation { form }) }
                .frame(minWidth: 380, minHeight: 480)
            #else
            stepNavigation { sheetChrome(form) }
            #endif
        }
    }

    private func sheetChrome(_ content: some View) -> some View {
        content
            .navigationTitle(editingTask == nil
                ? String(localized: "New Task", bundle: .module)
                : String(localized: "Edit Task", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancelButton }
                ToolbarItem(placement: .confirmationAction) { saveButton }
            }
    }

    private func stepNavigation(@ViewBuilder _ content: () -> some View) -> some View {
        StepEditorNavigation(
            model: stepModel, ownerTitle: trimmedTitle,
            completeLabel: String(localized: "Complete Task", bundle: .module),
            canComplete: editingTask?.isCompleted != true && !trimmedTitle.isEmpty,
            onComplete: completeTask,
            content: content
        )
    }

    private var form: some View {
        Form {
            Section {
                titleField
                TaskNotesField(notes: $notes)
            } footer: {
                choices
            }

            if picksDate || estimate.picksMinutes {
                Section {
                    if picksDate { TaskDueRow(due: $timing.due) }
                    if estimate.picksMinutes { durationRow }
                }
            }

            TaskStepsSection(model: stepModel, parentID: nil)

            Section {
                if timing.due.date != nil { reminderRow }
                if editingTask?.isCompleted != true {
                    TaskRecurrenceEditor(rule: repeatRule, dueDay: timing.due.date ?? engine.currentDate)
                }
                previousOccurrences
            } footer: {
                if timing.reminder != nil, reminders?.authorizationDenied == true {
                    Label {
                        Text("Notifications are off. Allow them in Settings to receive reminders.", bundle: .module)
                    } icon: {
                        Image(systemName: "bell.slash")
                    }
                    .font(.footnote)
                }
            }

            if let task = editingTask, engine.activeSession?.taskID != task.id {
                Section {
                    deleteButton(task)
                }
            }
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("task-detail-form")
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            #if os(macOS)
            if editingTask == nil { titleFocused = true }
            #endif
        }
        .task { await reminders?.refreshAuthorization() }
    }

    private var titleField: some View {
        let prompt = Text("What do you want to do?", bundle: .module)
        return TextField(text: $title, prompt: prompt, axis: .vertical) { EmptyView() }
            .font(.body)
            .labelsHidden()
            .accessibilityLabel(prompt)
            .accessibilityIdentifier("task-detail-title")
            .focused($titleFocused)
            .onSubmit { submit() }
            .onChange(of: title, handleTitleChange)
            #if os(iOS)
            .submitLabel(.done)
            #endif
    }

    private func singleLineTitle(_ value: String) -> String {
        value.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    private func handleTitleChange(from previous: String, to updated: String) {
        // A vertical TextField inserts Return instead of sending an onSubmit event.
        guard updated.contains(where: \.isNewline) else { return }
        let insertions = updated.difference(from: previous).insertions
        if insertions.count == 1, case .insert(_, let character, _) = insertions.first, character.isNewline {
            title = previous
            submit()
        } else {
            title = singleLineTitle(updated)
        }
    }

    private var cancelButton: some View {
        Button(String(localized: "Cancel", bundle: .module)) {
            if let unsavedChanges { unsavedChanges.cancel(editorID) } else { close() }
        }
            .accessibilityIdentifier("task-detail-cancel")
    }

    private var saveButton: some View {
        Button(saveTitle) { submit() }
            .disabled(trimmedTitle.isEmpty)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("task-detail-save")
    }

    /// On the canvas under the title, as in the small New Task sheet.
    private var choices: some View {
        DurationChipLayout(spacing: 6) {
            TaskDueMenu(due: $timing.due, now: engine.currentDate)
            TaskImportanceMenu(score: $importanceScore)
            TaskEstimateMenu(choice: $estimate, automaticMinutes: automaticMinutes)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // In line with the edge of the card, so three choices fit on a small iPhone and in the Mac inspector.
        #if os(iOS)
        .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 6, trailing: 0))
        #else
        .padding(.horizontal, -10)
        #endif
    }

    private var picksDate: Bool {
        timing.due.day(now: engine.currentDate, calendar: calendar) == .other
    }

    private var repeatRule: Binding<TaskRepeatRule> {
        Binding { timing.repeatRule } set: { timing.setRepeatRule($0, now: engine.currentDate, calendar: calendar) }
    }

    private var durationRow: some View {
        Stepper(value: Binding { estimate.minutes ?? 60 } set: { estimate.minutes = $0 }, in: 10...480, step: 5) {
            HStack {
                Text("Estimated duration", bundle: .module)
                Spacer()
                Text(FocusText.compactMinutes(estimate.minutes ?? 60))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("task-estimate-minutes")
    }

    private var reminderRow: some View {
        #if os(macOS)
        // A picker with a label cuts a long value in a narrow pane. This row moves it to a second line first.
        LabeledContent {
            reminderPicker.labelsHidden().fixedSize()
        } label: {
            TaskFormLabel(title: Text("Reminder", bundle: .module), symbol: "bell").accessibilityHidden(true)
        }
        #else
        reminderPicker
        #endif
    }

    private var reminderPicker: some View {
        Picker(selection: $timing.reminder) {
            Text("None", bundle: .module).tag(nil as TaskReminder?)
            ForEach(TaskReminder.options(allDay: timing.due.isAllDay), id: \.self) { option in
                Text(option.localizedTitle(morning: morningLabel)).tag(Optional(option))
            }
        } label: {
            TaskFormLabel(title: Text("Reminder", bundle: .module), symbol: "bell")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("task-reminder-picker")
    }

    private var morningLabel: String {
        let day = timing.due.date ?? engine.currentDate
        let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        return morning.formatted(.dateTime.hour().minute())
    }
}

private extension NewTaskSheet {
    func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func completeTask() {
        guard let editingTask else { return submit(completing: true) }
        questions.askForTime(engine, ending: .task(editingTask.id)) { submit(completing: true) }
    }

    func submit(completing: Bool = false) {
        guard !trimmedTitle.isEmpty else { return }
        store(completing: completing)
        close()
    }

    func store(completing: Bool = false) {
        let draft = draft
        let savedID: UUID
        if let existing = editingTask {
            guard engine.tasks.contains(where: { $0.id == existing.id }) else { return }
            engine.updateTask(existing.id, from: openedTask ?? existing, to: draft, calendar: calendar)
            savedID = existing.id
        } else {
            guard let created = engine.addTask(
                title: draft.title, importanceScore: draft.importanceScore, deadline: draft.deadline,
                isDueAllDay: draft.isDueAllDay, reminder: draft.reminder, userOverrideMinutes: draft.userOverrideMinutes,
                select: false, notes: draft.notes, repeatRule: draft.repeatRule, calendar: calendar, steps: draft.steps
            ) else { return }
            savedID = created.id
        }
        onSaved?(savedID)
        if completing { touchFeedback.press(engine) { engine.completeTaskWithDoneSteps(savedID) } }
    }

    @ViewBuilder
    var previousOccurrences: some View {
        if let task = editingTask {
            let values = engine.previousOccurrenceMinutes(for: task).suffix(3)
            if !values.isEmpty {
                LabeledContent {
                    Text(values.map { FocusText.compactMinutes(Int($0.rounded())) }.joined(separator: "  "))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } label: {
                    TaskFormLabel(title: Text("Previous Occurrences", bundle: .module))
                }
            }
        }
    }

    func deleteButton(_ task: TaskItem) -> some View {
        Button(role: .destructive) {
            if task.recurrence != nil {
                confirmingRecurringDeletion = true
            } else {
                delete(task.id)
            }
        } label: {
            Text("Delete Task", bundle: .module)
        }
        .accessibilityIdentifier("task-detail-delete")
        .confirmRepeatingTaskDeletion(isPresented: $confirmingRecurringDeletion) { delete(task.id) }
    }

    func delete(_ id: UUID) {
        engine.deleteTask(id)
        close()
    }
}

private extension TaskReminder {
    func localizedTitle(morning: String) -> String {
        switch self {
        case .atTime: String(localized: "At Time of Event", bundle: .module)
        case .fiveMinutesBefore: String(localized: "5 Minutes Before", bundle: .module)
        case .thirtyMinutesBefore: String(localized: "30 Minutes Before", bundle: .module)
        case .oneHourBefore: String(localized: "1 Hour Before", bundle: .module)
        case .oneDayBefore: String(localized: "1 Day Before", bundle: .module)
        case .dayAtNine: String(localized: "On the Day at \(morning)", bundle: .module)
        case .dayBeforeAtNine: String(localized: "The Day Before at \(morning)", bundle: .module)
        }
    }
}
