import SwiftUI
import YishiCore

/// Minimal low-friction sheet for adding or editing a task with live slack-derived quadrant preview.
///
/// Users never tag urgency manually: urgency and quadrant are computed automatically from deadline and duration.
public struct NewTaskSheet: View {
    private enum DeadlineChoice: Hashable {
        case today
        case tomorrow
        case thisWeek
        case none
        case custom
    }

    private enum DurationChoice: Hashable {
        case auto
        case minutes25
        case minutes60
        case minutes120
        case custom
    }

    @Environment(\.dismiss) private var dismiss

    private let engine: PomodoroEngine
    private let editingTask: TaskItem?
    private let onSaved: ((UUID) -> Void)?

    @State private var title: String
    @State private var importanceScore: Double
    @State private var deadlineChoice: DeadlineChoice
    @State private var customDeadline: Date
    @State private var durationChoice: DurationChoice
    @State private var customMinutes: Int
    @FocusState private var titleFocused: Bool

    public init(
        engine: PomodoroEngine,
        editingTask: TaskItem? = nil,
        onSaved: ((UUID) -> Void)? = nil
    ) {
        self.engine = engine
        self.editingTask = editingTask
        self.onSaved = onSaved

        let now = engine.currentDate
        let defaultTomorrow = Self.defaultDeadline(for: .tomorrow, now: now) ?? now.addingTimeInterval(24 * 3600)

        if let task = editingTask {
            _title = State(initialValue: task.title)
            _importanceScore = State(initialValue: task.importanceScore)
            if let existingDeadline = task.deadline {
                _deadlineChoice = State(initialValue: .custom)
                _customDeadline = State(initialValue: existingDeadline)
            } else {
                _deadlineChoice = State(initialValue: .none)
                _customDeadline = State(initialValue: defaultTomorrow)
            }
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
            _deadlineChoice = State(initialValue: .none)
            _customDeadline = State(initialValue: defaultTomorrow)
            _durationChoice = State(initialValue: .auto)
            _customMinutes = State(initialValue: 60)
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedDeadline: Date? {
        switch deadlineChoice {
        case .today, .tomorrow, .thisWeek:
            return Self.defaultDeadline(for: deadlineChoice, now: engine.currentDate)
        case .none:
            return nil
        case .custom:
            return customDeadline
        }
    }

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
        NavigationStack {
            Form {
                Section {
                    liveQuadrantBanner
                    TextField(String(localized: "What do you want to work on?", bundle: .module), text: $title)
                        .focused($titleFocused)
                        .onSubmit(submit)
                }

                Section(String(localized: "Importance (vertical axis)", bundle: .module)) {
                    importanceChips
                }

                Section(String(localized: "Deadline (optional)", bundle: .module)) {
                    deadlineChips
                    if deadlineChoice == .custom {
                        DatePicker(
                            String(localized: "Deadline", bundle: .module),
                            selection: $customDeadline,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }
                }

                Section(String(localized: "Estimated duration (optional)", bundle: .module)) {
                    durationChips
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
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editingTask == nil
                ? String(localized: "New Task", bundle: .module)
                : String(localized: "Edit Task", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editingTask == nil
                        ? String(localized: "Add to Radar", bundle: .module)
                        : String(localized: "Save", bundle: .module), action: submit)
                        .disabled(trimmedTitle.isEmpty)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                #if os(macOS)
                titleFocused = true
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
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

    private var deadlineChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chipButton(String(localized: "Today", bundle: .module), isSelected: deadlineChoice == .today) {
                    deadlineChoice = .today
                }
                chipButton(String(localized: "Tomorrow", bundle: .module), isSelected: deadlineChoice == .tomorrow) {
                    deadlineChoice = .tomorrow
                }
                chipButton(String(localized: "This Week", bundle: .module), isSelected: deadlineChoice == .thisWeek) {
                    deadlineChoice = .thisWeek
                }
                chipButton(String(localized: "No deadline", bundle: .module), isSelected: deadlineChoice == .none) {
                    deadlineChoice = .none
                }
                chipButton(String(localized: "Custom", bundle: .module), isSelected: deadlineChoice == .custom) {
                    deadlineChoice = .custom
                }
            }
        }
    }

    private var durationChips: some View {
        let baselineMinutes = autoBaselineMinutes

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chipButton(String(
                    localized: "Auto: about \(FocusText.compactMinutes(baselineMinutes))",
                    bundle: .module
                ), isSelected: durationChoice == .auto) {
                    durationChoice = .auto
                }
                chipButton(FocusText.compactMinutes(25), isSelected: durationChoice == .minutes25) {
                    durationChoice = .minutes25
                }
                chipButton(FocusText.compactMinutes(60), isSelected: durationChoice == .minutes60) {
                    durationChoice = .minutes60
                }
                chipButton(FocusText.compactMinutes(120), isSelected: durationChoice == .minutes120) {
                    durationChoice = .minutes120
                }
                chipButton(String(localized: "Custom", bundle: .module), isSelected: durationChoice == .custom) {
                    durationChoice = .custom
                }
            }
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

    private func submit() {
        guard !trimmedTitle.isEmpty else { return }
        if let existing = editingTask {
            engine.updateTask(
                existing.id,
                title: trimmedTitle,
                importanceScore: importanceScore,
                deadline: resolvedDeadline,
                userOverrideMinutes: resolvedOverrideMinutes
            )
            onSaved?(existing.id)
        } else if let created = engine.addTask(
            title: trimmedTitle,
            importanceScore: importanceScore,
            deadline: resolvedDeadline,
            userOverrideMinutes: resolvedOverrideMinutes,
            select: false
        ) {
            onSaved?(created.id)
        }
        dismiss()
    }

    private static func defaultDeadline(for choice: DeadlineChoice, now: Date) -> Date? {
        let calendar = Calendar.current
        switch choice {
        case .today:
            let todayEnd = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now) ?? now
            return todayEnd > now ? todayEnd : now.addingTimeInterval(3 * 3600)
        case .tomorrow:
            let nextDay = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(24 * 3600)
            return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: nextDay) ?? nextDay
        case .thisWeek:
            let inFourDays = calendar.date(byAdding: .day, value: 4, to: now) ?? now.addingTimeInterval(96 * 3600)
            return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: inFourDays) ?? inFourDays
        case .none, .custom:
            return nil
        }
    }
}
