import SwiftUI
import YishiCore

/// Every completed task, the newest first, under the day it was completed.
struct CompletedTasksPage: View {
    let engine: PomodoroEngine
    @Binding var search: TaskSearch
    let onRestore: (UUID) -> Void
    let onInspect: (UUID) -> Void
    let onDelete: (UUID) -> Void

    var body: some View {
        TaskDaysPage(page: .completed, engine: engine, search: $search) { search, _, calendar in
            engine.completedTaskDays(matching: search, calendar: calendar)
        } row: { task, place, _, calendar in
            CompletedTaskRow(
                task: task, detail: PlanningFormatting.completedDetail(of: task, calendar: calendar), place: place,
                onRestore: { onRestore(task.id) }, onInspect: { onInspect(task.id) }
            )
            .contextMenu {
                Button {
                    onRestore(task.id)
                } label: {
                    Label(String(localized: "Restore to active", bundle: .module), systemImage: "arrow.uturn.backward.circle")
                }
                if engine.activeSession?.taskID != task.id {
                    Divider()
                    Button(role: .destructive) {
                        onDelete(task.id)
                    } label: {
                        Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
                    }
                }
            }
        }
    }
}

private struct CompletedTaskRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let task: CompletedTask
    let detail: String
    let place: PlanningRowPlace
    let onRestore: () -> Void
    let onInspect: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onRestore) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(YishiPalette.quadrantQ2Accent)
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Restore task \(task.title)", bundle: .module))
            .accessibilityIdentifier("task-restore-\(task.id)")

            Button(action: onInspect) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    if !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("completed-details-\(task.id)")
        }
        .padding(.horizontal, PlanningRowPlace.horizontalPadding)
        .padding(.vertical, 11)
        .planningCard(place, separatorInset: 34)
        .planningCardPreviewShape()
    }
}
