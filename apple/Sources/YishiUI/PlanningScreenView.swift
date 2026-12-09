import SwiftUI
import YishiCore

/// Planning screen combining the label-free 2D quadrant slack radar with the bidirectional anti-slip Next list.
public struct PlanningScreenView: View {
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    @Bindable private var engine: PomodoroEngine
    private let overrideNow: Date?
    private let onLaunchFocus: () -> Void

    @State private var showingNewTaskSheet: Bool = false
    @State private var editingTask: TaskItem?
    @State private var scrollRequestID: UUID?
    @State private var scrollToTopToken: Int = 0
    @State private var scrollToCompletedToken: Int = 0
    @State private var isCompletedExpanded: Bool = false

    public init(
        engine: PomodoroEngine,
        overrideNow: Date? = nil,
        onLaunchFocus: @escaping () -> Void
    ) {
        self.engine = engine
        self.overrideNow = overrideNow
        self.onLaunchFocus = onLaunchFocus
    }

    public var body: some View {
        TimelineView(.periodic(from: Self.tickAnchor, by: 60)) { context in
            let now = overrideNow ?? context.date
            let plan = engine.rankedPlan(at: now)
            let completedTasks = engine.completedTasksSortedByRecency
            planningContent(plan: plan, completedTasks: completedTasks, now: now)
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle("规划")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建任务")
            }
        }
        .sheet(isPresented: $showingNewTaskSheet) {
            NewTaskSheet(engine: engine) { createdID in
                engine.inspectPlanningTask(createdID)
                scrollRequestID = createdID
            }
        }
        .sheet(item: $editingTask) { task in
            NewTaskSheet(engine: engine, editingTask: task) { updatedID in
                engine.inspectPlanningTask(updatedID)
                scrollRequestID = updatedID
            }
        }
        .task(id: engine.pendingUndoCompletion?.id) {
            guard let noticeID = engine.pendingUndoCompletion?.id else { return }
            do {
                try await Task.sleep(for: .milliseconds(3500))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    engine.dismissPendingUndoCompletion(id: noticeID)
                }
            } catch {
                return
            }
        }
    }

    @ViewBuilder
    private func planningContent(
        plan: [PlannedTaskEvaluation],
        completedTasks: [TaskItem],
        now: Date
    ) -> some View {
        #if os(macOS)
        HStack(alignment: .top, spacing: 16) {
            radarSection(plan: plan, now: now, isCompact: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                listHeader(plan: plan)
                taskScrollList(plan: plan, completedTasks: completedTasks, now: now)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                undoToastOverlay
                    .padding(.horizontal, 4)
                    .padding(.bottom, 10)
            }
        }
        .padding(16)
        #else
        VStack(spacing: 10) {
            radarSection(plan: plan, now: now, isCompact: true)
                .padding(.horizontal, 16)
                .padding(.top, 6)

            listHeader(plan: plan)
                .padding(.horizontal, 20)

            taskScrollList(plan: plan, completedTasks: completedTasks, now: now)
        }
        .overlay(alignment: .bottom) {
            undoToastOverlay
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        #endif
    }

    @ViewBuilder
    private var undoToastOverlay: some View {
        if let notice = engine.pendingUndoCompletion {
            PlanningUndoToastPill(notice: notice) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    _ = engine.restoreTask(notice.taskID)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func radarSection(
        plan: [PlannedTaskEvaluation],
        now: Date,
        isCompact: Bool
    ) -> some View {
        PlanningRadarView(
            evaluations: plan,
            selectedTaskID: engine.inspectedTaskID,
            now: now,
            isCompact: isCompact,
            onSelectTask: { taskID in
                withAnimation(.easeInOut(duration: 0.18)) {
                    engine.toggleRadarTaskInspection(taskID)
                }
                if let inspected = engine.inspectedTaskID {
                    scrollRequestID = inspected
                } else {
                    scrollToTopToken += 1
                }
            },
            onClearSelection: {
                withAnimation(.easeInOut(duration: 0.18)) {
                    engine.clearPlanningInspection()
                }
                scrollToTopToken += 1
            },
            onCommitImportance: { taskID, newScore in
                withAnimation(.easeInOut(duration: 0.22)) {
                    engine.updateImportance(for: taskID, importanceScore: newScore)
                    engine.inspectPlanningTask(taskID)
                }
                scrollRequestID = taskID
            }
        )
    }

    private func listHeader(plan: [PlannedTaskEvaluation]) -> some View {
        let nextID = plan.first?.id
        let showBackToNext = engine.inspectedTaskID != nil && engine.inspectedTaskID != nextID

        return HStack {
            Text("防滑落顺位 · \(plan.count) 项")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()

            if showBackToNext {
                Button("回到 Next") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        engine.clearPlanningInspection()
                    }
                    scrollToTopToken += 1
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(YishiPalette.subtleFill, in: Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private func taskScrollList(
        plan: [PlannedTaskEvaluation],
        completedTasks: [TaskItem],
        now: Date
    ) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if plan.isEmpty {
                        emptyPlanView
                    } else {
                        ForEach(plan) { evaluation in
                            taskRow(for: evaluation, now: now)
                                .id(evaluation.id)
                                .contextMenu {
                                    rowContextMenu(for: evaluation)
                                }
                        }
                    }

                    if !completedTasks.isEmpty {
                        completedDisclosureSection(completedTasks: completedTasks, now: now)
                    }
                }
                #if os(iOS)
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 96)
                #else
                .padding(.trailing, 4)
                .padding(.bottom, 64)
                #endif
            }
            .onAppear {
                guard let targetID = engine.inspectedTaskID else { return }
                proxy.scrollTo(targetID, anchor: .center)
            }
            .onChange(of: engine.inspectedTaskID) { _, targetID in
                guard let targetID else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
            }
            .onChange(of: scrollRequestID) { _, targetID in
                guard let targetID else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
                scrollRequestID = nil
            }
            .onChange(of: scrollToTopToken) { _, _ in
                guard let firstID = plan.first?.id else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(firstID, anchor: .top)
                }
            }
            .onChange(of: scrollToCompletedToken) { _, _ in
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo("completed-section-bottom", anchor: .bottom)
                }
            }
        }
    }

    private var emptyPlanView: some View {
        ContentUnavailableView {
            Label("还没有待办事项", systemImage: "square.grid.2x2")
        } description: {
            Text("录入第一项任务后，系统会自动计算松弛度并落位到四象限雷达。")
        } actions: {
            Button("新建任务") {
                showingNewTaskSheet = true
            }
            .buttonStyle(.borderedProminent)
            .tint(YishiPalette.focus)
        }
        .padding(.top, 20)
    }

    @ViewBuilder
    private func completedDisclosureSection(completedTasks: [TaskItem], now: Date) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isCompletedExpanded.toggle()
            }
            if isCompletedExpanded {
                scrollToCompletedToken += 1
            }
        } label: {
            HStack(spacing: 6) {
                Text("已完成 · \(completedTasks.count) 项")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCompletedExpanded ? 90 : 0))
            }
            .padding(.horizontal, 6)
            .padding(.top, 10)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("已完成任务，共 \(completedTasks.count) 项")
        .accessibilityValue(isCompletedExpanded ? "已展开" : "已折叠")

        if isCompletedExpanded {
            ForEach(completedTasks) { task in
                PlanningCompletedTaskRow(
                    task: task,
                    actualMinutes: engine.actualMinutes(for: task.id),
                    now: now,
                    onRestore: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            _ = engine.restoreTask(task.id)
                        }
                    }
                )
                .contextMenu {
                    completedRowContextMenu(for: task)
                }
            }

            Color.clear
                .frame(height: 1)
                .id("completed-section-bottom")
        }
    }

    @ViewBuilder
    private func completedRowContextMenu(for task: TaskItem) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                _ = engine.restoreTask(task.id)
            }
        } label: {
            Label("恢复为未完成", systemImage: "arrow.uturn.backward.circle")
        }

        if engine.activeSession?.taskID != task.id {
            Divider()
            Button(role: .destructive) {
                engine.deleteTask(task.id)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func taskRow(for evaluation: PlannedTaskEvaluation, now: Date) -> some View {
        let isSelected = engine.inspectedTaskID == evaluation.id
        if evaluation.rank == 1 {
            PlanningNextHeroRow(
                evaluation: evaluation,
                pips: engine.effortPips(for: evaluation.task, at: now),
                isSelected: isSelected,
                now: now,
                onTap: {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        engine.inspectPlanningTask(evaluation.id)
                    }
                },
                onComplete: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        _ = engine.completeTask(evaluation.id)
                    }
                },
                onLaunchFocus: {
                    engine.launchFocus(on: evaluation.id)
                    onLaunchFocus()
                }
            )
        } else {
            PlanningStandardTaskRow(
                evaluation: evaluation,
                isSelected: isSelected,
                now: now,
                onTap: {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        engine.inspectPlanningTask(evaluation.id)
                    }
                },
                onComplete: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        _ = engine.completeTask(evaluation.id)
                    }
                },
                onLaunchFocus: {
                    engine.launchFocus(on: evaluation.id)
                    onLaunchFocus()
                }
            )
        }
    }

    @ViewBuilder
    private func rowContextMenu(for evaluation: PlannedTaskEvaluation) -> some View {
        Button {
            engine.launchFocus(on: evaluation.id)
            onLaunchFocus()
        } label: {
            Label("开始专注", systemImage: "play.fill")
        }

        Button {
            editingTask = evaluation.task
        } label: {
            Label("编辑任务", systemImage: "pencil")
        }

        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                _ = engine.completeTask(evaluation.id)
            }
        } label: {
            Label("标记完成", systemImage: "checkmark.circle")
        }

        if engine.activeSession?.taskID != evaluation.id {
            Divider()
            Button(role: .destructive) {
                engine.deleteTask(evaluation.id)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}
