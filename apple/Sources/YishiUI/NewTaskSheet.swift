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
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?

    private let engine: PomodoroEngine
    private let editingTask: TaskItem?
    private let embedded: Bool
    private let onClose: (() -> Void)?
    private let onSaved: ((UUID) -> Void)?

    @State private var title: String
    @State private var notes: String
    @State private var repeatRule: TaskRepeatRule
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
        _repeatRule = State(initialValue: editingTask?.recurrence?.rule ?? TaskRepeatRule(.never))

        if let task = editingTask {
            _title = State(initialValue: task.title)
            _importanceScore = State(initialValue: task.importanceScore)
            if let overrideMinutes = task.userOverrideMinutes {
                switch overrideMinutes {
                case 25: _durationChoice = State(initialValue: .minutes25)
                case 60: _durationChoice = State(initialValue: .minutes60)
                case 120: _durationChoice = State(initialValue: .minutes120)
                default: _durationChoice = State(initialValue: .custom)
                }
                _customMinutes = State(initialValue: overrideMinutes)
            } else {
                _durationChoice = State(initialValue: .auto)
                _customMinutes = State(initialValue: 60)
            }
        } else {
            _title = State(initialValue: "")
            _importanceScore = State(initialValue: TaskImportancePreset.important.score)
            _durationChoice = State(initialValue: .auto)
            _customMinutes = State(initialValue: 60)
        }
    }

    private var trimmedTitle: String {
        singleLineTitle(title).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedDeadline: Date? {
        guard hasDueDate else { return nil }
        guard hasDueTime else { return TaskItem.encodedAllDayDeadline(for: dueDay, calendar: calendar) }
        let time = calendar.dateComponents([.hour, .minute], from: dueTime)
        return calendar.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: dueDay)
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

    public var body: some View {
        if embedded {
            form
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        Divider()
                        HStack {
                            cancelButton
                            Spacer()
                            saveButton.buttonStyle(.borderedProminent)
                        }
                        .padding(12)
                    }
                    .background(.bar)
                }
        } else {
            NavigationStack {
                form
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
            #if os(macOS)
            .frame(minWidth: 380, minHeight: 480)
            #endif
        }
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

            Section(String(localized: "Importance (vertical axis)", bundle: .module)) {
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
        let prompt = Text("What do you want to work on?", bundle: .module)
        return TextField(text: $title, prompt: prompt, axis: .vertical) { EmptyView() }
            .font(.body)
            .labelsHidden()
            .accessibilityLabel(prompt)
            .accessibilityIdentifier("task-detail-title")
            .focused($titleFocused)
            .onSubmit(submit)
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
        Button(String(localized: "Cancel", bundle: .module), action: close)
            .accessibilityIdentifier("task-detail-cancel")
    }

    private var saveButton: some View {
        Button(editingTask == nil
            ? String(localized: "Add to Radar", bundle: .module)
            : String(localized: "Save", bundle: .module), action: submit)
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

    private var importanceChips: some View {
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

    private func chipButton(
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

}

private extension NewTaskSheet {
    func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    func submit() {
        guard !trimmedTitle.isEmpty else { return }
        if let existing = editingTask {
            engine.updateTask(
                existing.id,
                title: trimmedTitle,
                importanceScore: importanceScore,
                deadline: resolvedDeadline,
                userOverrideMinutes: resolvedOverrideMinutes,
                isDueAllDay: !hasDueTime,
                reminder: resolvedReminder,
                notes: notes,
                repeatRule: repeatRule,
                calendar: calendar
            )
            onSaved?(existing.id)
        } else if let created = engine.addTask(
            title: trimmedTitle,
            importanceScore: importanceScore,
            deadline: resolvedDeadline,
            isDueAllDay: !hasDueTime,
            reminder: resolvedReminder,
            userOverrideMinutes: resolvedOverrideMinutes,
            select: false,
            notes: notes,
            repeatRule: repeatRule,
            calendar: calendar
        ) {
            onSaved?(created.id)
        }
        close()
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

/// Packs native buttons at their intrinsic widths, wrapping at the available form width.
private struct DurationChipLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = chipFrames(in: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (chip, frame) in zip(subviews, chipFrames(in: bounds.width, subviews: subviews)) {
            chip.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func chipFrames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var rowTop: CGFloat = 0
        var rowHeight: CGFloat = 0
        var nextX: CGFloat = 0
        return subviews.map { chip in
            let idealWidth = chip.sizeThatFits(.unspecified).width
            let size = chip.sizeThatFits(ProposedViewSize(width: min(idealWidth, width), height: nil))
            if nextX > 0, nextX + size.width > width {
                rowTop += rowHeight + spacing
                rowHeight = 0
                nextX = 0
            }
            let frame = CGRect(origin: CGPoint(x: nextX, y: rowTop), size: size)
            nextX = frame.maxX + spacing
            rowHeight = max(rowHeight, size.height)
            return frame
        }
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
