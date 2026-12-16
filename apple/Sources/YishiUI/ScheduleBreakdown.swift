import SwiftUI
import YishiCore

struct ScheduleBreakdown: View {
    let model: ScheduleDay
    @Binding var selection: UUID?
    @Binding var detail: ScheduleDetail?
    let showsTasks: Bool
    let showsEvents: Bool
    let detailContent: (ScheduleDetail) -> ScheduleDetailView

    var body: some View {
        List {
            if showsTasks {
                Section {
                    if model.tasks.isEmpty {
                        Text("No Timed Sessions", bundle: .module)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.tasks, content: taskRow)
                } header: {
                    if showsEvents {
                        Text("Time by Task", bundle: .module)
                    }
                }
            }
            if showsEvents {
                Section {
                    if model.events.isEmpty {
                        Text("No Calendar Events", bundle: .module)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.events, content: eventRow)
                } header: {
                    Text("Calendar", bundle: .module)
                }
            }
        }
        .accessibilityIdentifier("schedule-breakdown")
    }

    private func taskRow(_ task: ScheduleDay.Task) -> some View {
        let isSelected = selection == task.id
        return Button {
            selection = isSelected ? nil : task.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(task.title)
                        .font(.subheadline.weight(.medium))
                    TaskEffortDots(pips: task.pips, diameter: 8, limit: 7)
                }
                Spacer(minLength: 4)
                Text(ScheduleFormatting.duration(task.spentSeconds))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(YishiPalette.focus)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("schedule-task-\(task.id)")
        .listRowBackground(isSelected ? YishiPalette.focusTrack : Color.clear)
    }

    private func eventRow(_ item: ScheduleDay.Event) -> some View {
        let target = ScheduleDetail.event(item.event, inInspector: true)
        return Button { detail = target } label: {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(YishiPalette.scheduleCalendarTint(item.event))
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.event.title)
                    Text(ScheduleFormatting.timeRange(item.event.startDate, item.event.endDate))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .schedulePopover(for: target.id, selection: $detail, content: detailContent)
    }
}
