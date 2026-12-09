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
            title: trimmedTitle.isEmpty ? "新任务" : trimmedTitle,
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
            title: trimmedTitle.isEmpty ? "新任务" : trimmedTitle,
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
                    TextField("接下来想推进什么？（仅标题必填）", text: $title)
                        .focused($titleFocused)
                        .onSubmit(submit)
                }

                Section("重要度（纵轴）") {
                    importanceChips
                }

                Section("截止时间（可选 · 自动推导紧迫度）") {
                    deadlineChips
                    if deadlineChoice == .custom {
                        DatePicker(
                            "截止时间",
                            selection: $customDeadline,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }
                }

                Section("预估耗时（可选 · 覆盖自动基线）") {
                    durationChips
                    if durationChoice == .custom {
                        Stepper(value: $customMinutes, in: 10...480, step: 5) {
                            HStack {
                                Text("手动耗时")
                                Spacer()
                                Text("\(customMinutes)m")
                                    .font(.body.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editingTask == nil ? "新任务" : "编辑任务")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editingTask == nil ? "加入雷达" : "保存", action: submit)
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
            Text("自动落位：\(PlanningFormatting.quadrantPreviewLabel(for: preview.quadrant))")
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
            chipButton("重要", isSelected: importanceScore >= TaskItem.importanceThreshold) {
                importanceScore = TaskImportancePreset.important.score
            }
            chipButton("普通", isSelected: importanceScore < TaskItem.importanceThreshold) {
                importanceScore = TaskImportancePreset.normal.score
            }
            Spacer()
        }
    }

    private var deadlineChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chipButton("今天截", isSelected: deadlineChoice == .today) {
                    deadlineChoice = .today
                }
                chipButton("明天截", isSelected: deadlineChoice == .tomorrow) {
                    deadlineChoice = .tomorrow
                }
                chipButton("本周", isSelected: deadlineChoice == .thisWeek) {
                    deadlineChoice = .thisWeek
                }
                chipButton("无 DDL", isSelected: deadlineChoice == .none) {
                    deadlineChoice = .none
                }
                chipButton("自定义", isSelected: deadlineChoice == .custom) {
                    deadlineChoice = .custom
                }
            }
        }
    }

    private var durationChips: some View {
        let baselineMinutes = autoBaselineMinutes

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chipButton("自动 ~\(baselineMinutes)m", isSelected: durationChoice == .auto) {
                    durationChoice = .auto
                }
                chipButton("25m", isSelected: durationChoice == .minutes25) {
                    durationChoice = .minutes25
                }
                chipButton("1h", isSelected: durationChoice == .minutes60) {
                    durationChoice = .minutes60
                }
                chipButton("2h", isSelected: durationChoice == .minutes120) {
                    durationChoice = .minutes120
                }
                chipButton("自定义", isSelected: durationChoice == .custom) {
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
