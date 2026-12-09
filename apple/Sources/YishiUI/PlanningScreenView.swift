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
            planningContent(plan: plan, now: now)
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
    }

    @ViewBuilder
    private func planningContent(plan: [PlannedTaskEvaluation], now: Date) -> some View {
        #if os(macOS)
        HStack(alignment: .top, spacing: 16) {
            radarSection(plan: plan, now: now, isCompact: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                listHeader(plan: plan)
                taskScrollList(plan: plan, now: now)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
        #else
        VStack(spacing: 10) {
            radarSection(plan: plan, now: now, isCompact: true)
                .padding(.horizontal, 16)
                .padding(.top, 6)

            listHeader(plan: plan)
                .padding(.horizontal, 20)

            taskScrollList(plan: plan, now: now)
        }
        #endif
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
        now: Date
    ) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                if plan.isEmpty {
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
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(plan) { evaluation in
                            taskRow(for: evaluation, now: now)
                                .id(evaluation.id)
                                .contextMenu {
                                    rowContextMenu(for: evaluation)
                                }
                        }
                    }
                    #if os(iOS)
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 84)
                    #else
                    .padding(.trailing, 4)
                    .padding(.bottom, 12)
                    #endif
                }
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
                        engine.completeTask(evaluation.id)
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
                        engine.completeTask(evaluation.id)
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
            engine.completeTask(evaluation.id)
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
