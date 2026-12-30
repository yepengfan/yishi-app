import SwiftUI
import YishiCore

/// Minimal low-friction sheet for adding or editing a task with live slack-derived quadrant preview.
///
/// Users never tag urgency manually: urgency and quadrant are computed automatically from deadline and duration.
public struct NewTaskSheet: View {
    private enum DurationChoice: CaseIterable {
        case auto
        case minutes25
        case minutes60
        case minutes120
        case custom

        init(minutes: Int?) {
            self = switch minutes {
            case nil: .auto
            case 25: .minutes25
            case 60: .minutes60
            case 120: .minutes120
            default: .custom
            }
        }
    }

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
    @State private var repeatRule: TaskRepeatRule
    @State private var timeQuestion = RecordedTimeQuestion()
    @State private var confirmingRecurringDeletion = false
    @State private var importanceScore: Double
    @State private var hasDueDate: Bool
    @State private var hasDueTime: Bool
    @State private var dueDay: Date
    @State private var dueTime: Date
    @State private var reminder: TaskReminder?
    @State private var durationChoice: DurationChoice
    @State private var customMinutes: Int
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

        let now = engine.currentDate
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let defaultTime = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        _hasDueDate = State(initialValue: editingTask?.deadline != nil)
        _hasDueTime = State(initialValue: editingTask?.deadline != nil && editingTask?.isDueAllDay == false)
        _dueDay = State(initialValue: editingTask?.displayDeadline(calendar: calendar) ?? tomorrow)
        _dueTime = State(initialValue: editingTask?.isDueAllDay == false ? editingTask?.deadline ?? defaultTime : defaultTime)
        _reminder = State(initialValue: editingTask?.reminder)
        _notes = State(initialValue: editingTask?.notes ?? "")
        _stepModel = State(initialValue: StepEditorModel(steps: editingTask?.steps ?? []))
        _openedTask = State(initialValue: editingTask)
        _repeatRule = State(initialValue: editingTask?.recurrence?.rule ?? TaskRepeatRule(.never))

        _title = State(initialValue: editingTask?.title ?? "")
        _importanceScore = State(initialValue: editingTask?.importanceScore ?? TaskImportancePreset.important.score)
        _durationChoice = State(initialValue: DurationChoice(minutes: editingTask?.userOverrideMinutes))
        _customMinutes = State(initialValue: editingTask?.userOverrideMinutes ?? 60)
        if let quickAdd { take(quickAdd, now: now, calendar: calendar) }
    }

    /// Continues what the small New Task sheet holds.
    private mutating func take(_ quickAdd: QuickAddDraft, now: Date, calendar: Calendar) {
        // Nothing is saved yet, so leaving has to ask about what the small sheet already held.
        _openedDraft = State(initialValue: .empty)
        _title = State(initialValue: quickAdd.title)
        _importanceScore = State(initialValue: quickAdd.importance.score)
        _durationChoice = State(initialValue: DurationChoice(minutes: quickAdd.minutes))
        guard let day = quickAdd.dueDay(now: now, calendar: calendar) else { return }
        _hasDueDate = State(initialValue: true)
        _hasDueTime = State(initialValue: !quickAdd.isDueAllDay)
        _dueDay = State(initialValue: day)
        if !quickAdd.isDueAllDay { _dueTime = State(initialValue: day) }
        _reminder = State(initialValue: quickAdd.reminder)
    }

    private var trimmedTitle: String {
        TaskDraft.singleLine(title)
    }

    private var resolvedDeadline: Date? {
        guard hasDueDate else { return nil }
        guard hasDueTime else { return TaskItem.encodedAllDayDeadline(for: dueDay, calendar: calendar) }
        return TaskDraft.dueDate(day: dueDay, time: dueTime, calendar: calendar)
    }

    private var resolvedReminder: TaskReminder? { hasDueDate ? reminder : nil }

    private var resolvedOverrideMinutes: Int? {
        switch durationChoice {
        case .auto: nil
        case .minutes25: 25
        case .minutes60: 60
        case .minutes120: 120
        case .custom: customMinutes
        }
    }

    private var autoBaselineMinutes: Int {
        let draft = TaskItem(
            id: editingTask?.id ?? UUID(uuidString: "ffffffff-ffff-ffff-ffff-ffffffffffff") ?? UUID(),
            title: trimmedTitle.isEmpty ? String(localized: "New Task", bundle: .module) : trimmedTitle,
            estimatedPomodoros: editingTask?.estimatedPomodoros,
            importanceScore: importanceScore,
            deadline: resolvedDeadline,
            isDueAllDay: !hasDueTime,
            userOverrideMinutes: nil,
            createdAt: editingTask?.createdAt ?? engine.currentDate
        )
        return DurationEstimator.estimate(
            for: draft,
            allTasks: engine.tasks,
            sessions: engine.sessions
        ).activeEstimateMinutes
    }

    private var previewEvaluation: PlannedTaskEvaluation {
        let draft = TaskItem(
            id: editingTask?.id ?? UUID(uuidString: "ffffffff-ffff-ffff-ffff-ffffffffffff") ?? UUID(),
            title: trimmedTitle.isEmpty ? String(localized: "New Task", bundle: .module) : trimmedTitle,
            estimatedPomodoros: editingTask?.estimatedPomodoros,
            importanceScore: importanceScore,
            deadline: resolvedDeadline,
            isDueAllDay: !hasDueTime,
            userOverrideMinutes: resolvedOverrideMinutes,
            createdAt: editingTask?.createdAt ?? engine.currentDate
        )
        return PlanningEngine.evaluateSingle(
            task: draft,
            allTasks: engine.tasks,
            sessions: engine.sessions,
            now: engine.currentDate
        )
    }

    private var draft: TaskDraft {
        TaskDraft(
            title: trimmedTitle, importanceScore: importanceScore, deadline: resolvedDeadline, isDueAllDay: !hasDueTime,
            reminder: resolvedReminder, userOverrideMinutes: resolvedOverrideMinutes, notes: notes,
            repeatRule: repeatRule, steps: stepModel.committedSteps()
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
            .asksRecordedTime(timeQuestion, engine: engine)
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
                liveQuadrantBanner
                titleField
                if embedded, let task = editingTask {
                    TaskEffortDots(pips: engine.effortPips(for: task)).accessibleSummary
                }
                TaskNotesField(notes: $notes)
            }

            TaskStepsSection(model: stepModel, parentID: nil)

            Section(String(localized: "Importance", bundle: .module)) {
                importanceChips
            }

            Section {
                dueControls
                if editingTask?.isCompleted != true {
                    TaskRecurrenceEditor(rule: $repeatRule, dueDay: dueDay)
                }
            } footer: {
                if resolvedReminder != nil, reminders?.authorizationDenied == true {
                    Label {
                        Text("Notifications are off. Allow them in Settings to receive reminders.", bundle: .module)
                    } icon: {
                        Image(systemName: "bell.slash")
                    }
                    .font(.footnote)
                }
            }

            Section(String(localized: "Estimated duration (optional)", bundle: .module)) {
                durationChips
                previousOccurrences
                if durationChoice == .custom {
                    Stepper(value: $customMinutes, in: 10...480, step: 5) {
                        HStack {
                            Text("Custom duration", bundle: .module)
                            Spacer()
                            Text(FocusText.compactMinutes(customMinutes))
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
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
        .onChange(of: repeatRule.preset) { _, preset in
            if preset != .never, !hasDueDate {
                dueDay = engine.currentDate
                hasDueDate = true
            }
        }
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

    @ViewBuilder
    private var dueControls: some View {
        Toggle(isOn: $hasDueDate) {
            Text("Due Date", bundle: .module)
        }
        .accessibilityIdentifier("task-due-toggle")
        .onChange(of: hasDueDate) { _, enabled in
            if enabled {
                reminder = hasDueTime ? .atTime : .dayAtNine
            } else {
                hasDueTime = false
                repeatRule.preset = .never
            }
        }

        if hasDueDate {
            DatePicker(selection: $dueDay, displayedComponents: .date) {
                Text("Date", bundle: .module)
            }
            .accessibilityIdentifier("task-due-date")

            Toggle(isOn: $hasDueTime) {
                Text("Time", bundle: .module)
            }
            .accessibilityIdentifier("task-time-toggle")
            .onChange(of: hasDueTime) { _, enabled in
                if reminder != nil { reminder = enabled ? .atTime : .dayAtNine }
            }

            if hasDueTime {
                DatePicker(selection: $dueTime, displayedComponents: .hourAndMinute) {
                    Text("Due Time", bundle: .module)
                }
                .monospacedDigit()
                .accessibilityIdentifier("task-due-time")
            }

            Picker(selection: $reminder) {
                Text("None", bundle: .module).tag(nil as TaskReminder?)
                ForEach(TaskReminder.options(allDay: !hasDueTime), id: \.self) { option in
                    Text(option.localizedTitle(morning: morningLabel)).tag(Optional(option))
                }
            } label: {
                Text("Reminder", bundle: .module)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("task-reminder-picker")
        }
    }

    private var morningLabel: String {
        let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: dueDay) ?? dueDay
        return morning.formatted(.dateTime.hour().minute())
    }

    private var liveQuadrantBanner: some View {
        let preview = previewEvaluation
        let badgeColor = YishiPalette.quadrantAccent(for: preview.quadrant)

        return HStack {
            Text("Radar placement: \(PlanningFormatting.quadrantPreviewLabel(for: preview.quadrant))", bundle: .module)
                .font(.caption.weight(.semibold))
                .foregroundStyle(badgeColor)
            Spacer()
            Text(PlanningFormatting.durationLabel(minutes: preview.estimate.activeEstimateMinutes))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var durationChips: some View {
        let baselineMinutes = autoBaselineMinutes

        return DurationChipLayout(spacing: 6) {
            ForEach(DurationChoice.allCases, id: \.self) { choice in
                durationChip(choice, baselineMinutes: baselineMinutes)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func durationChip(_ choice: DurationChoice, baselineMinutes: Int) -> some View {
        let label = switch choice {
        case .auto: String(localized: "Auto: about \(FocusText.compactMinutes(baselineMinutes))", bundle: .module)
        case .minutes25: FocusText.compactMinutes(25)
        case .minutes60: FocusText.compactMinutes(60)
        case .minutes120: FocusText.compactMinutes(120)
        case .custom: String(localized: "Custom", bundle: .module)
        }
        return chipButton(label, isSelected: durationChoice == choice) {
            durationChoice = choice
        }
    }
}

private extension NewTaskSheet {
    var importanceChips: some View {
        HStack(spacing: 8) {
            chipButton(String(
                localized: "Important",
                bundle: .module
            ), isSelected: importanceScore >= TaskItem.importanceThreshold) {
                importanceScore = TaskImportancePreset.important.score
            }
            chipButton(String(localized: "Normal", bundle: .module), isSelected: importanceScore < TaskItem.importanceThreshold) {
                importanceScore = TaskImportancePreset.normal.score
            }
            Spacer()
        }
    }

    func chipButton(
        _ label: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(isSelected ? YishiPalette.chipSelectedInk : Color.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(isSelected ? YishiPalette.chipSelectedFill : YishiPalette.subtleFill)
                )
        }
        .buttonStyle(.plain)
    }

    func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func completeTask() {
        guard let editingTask else { return submit(completing: true) }
        timeQuestion.ask(engine, ending: .task(editingTask.id)) { submit(completing: true) }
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
                    Text("Previous Occurrences", bundle: .module)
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
