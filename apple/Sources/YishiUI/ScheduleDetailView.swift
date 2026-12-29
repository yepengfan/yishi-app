import SwiftUI
import YishiCore

enum ScheduleDetail: Identifiable {
    enum Route: Hashable {
        case event(CalendarEvent.OccurrenceID, inInspector: Bool)
        case focus(UUID)
    }

    case event(CalendarEvent, inInspector: Bool)
    case focus(ScheduleDay.Focus)

    var isEvent: Bool {
        if case .event = self { return true }
        return false
    }

    var id: Route {
        switch self {
        case .event(let event, let inspector): .event(event.occurrenceID, inInspector: inspector)
        case .focus(let block): .focus(block.id)
        }
    }
}

struct ScheduleDetailView: View {
    let detail: ScheduleDetail
    let engine: PomodoroEngine
    let loadEventDetails: (CalendarEvent) async -> CalendarEventDetails?
    let onOpenTask: (UUID) -> Void
    let onClose: () -> Void

    var body: some View {
        switch detail {
        case .event(let event, _):
            ScheduleEventDetail(event: event, loadDetails: loadEventDetails, onClose: onClose)
        case .focus(let block):
            focusDetails(block)
        }
    }

    private func focusDetails(_ block: ScheduleDay.Focus) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                focus(block)
                #if os(macOS)
                Button(String(localized: "Done", bundle: .module), action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("schedule-detail-done")
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        #if os(macOS)
        .frame(width: 300, height: 235)
        #endif
    }

    private func focus(_ block: ScheduleDay.Focus) -> some View {
        let task = engine.tasks.first { $0.id == block.taskID }
        return VStack(alignment: .leading, spacing: 12) {
            Text(task?.title ?? block.title)
                .font(.title3.bold())
                .accessibilityIdentifier("schedule-focus-detail")
            Text(ScheduleFormatting.timeRange(block.fullInterval.start, block.fullInterval.end))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Text(ScheduleFormatting.duration(block.actualSeconds))
                .font(.headline.monospacedDigit())
            Text(Self.label(for: block.status))
                .font(.subheadline)
            if let task {
                Button(String(localized: "Open Task", bundle: .module)) { onOpenTask(task.id) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("schedule-open-task")
            }
        }
    }

    static func label(for status: ScheduleDay.Focus.Status) -> String {
        switch status {
        case .completed: String(localized: "Completed", bundle: .module)
        case .stoppedEarly: String(localized: "Stopped Early", bundle: .module)
        case .overrun: String(localized: "Overrun", bundle: .module)
        case .running: String(localized: "In progress", bundle: .module)
        case .paused: String(localized: "Paused", bundle: .module)
        }
    }
}

extension View {
    @ViewBuilder
    func schedulePopover(
        for id: ScheduleDetail.Route, selection: Binding<ScheduleDetail?>,
        content: @escaping (ScheduleDetail) -> ScheduleDetailView
    ) -> some View {
        #if os(macOS)
        popover(isPresented: Binding(
            get: { selection.wrappedValue?.id == id },
            set: { if !$0, selection.wrappedValue?.id == id { selection.wrappedValue = nil } }
        )) {
            if let item = selection.wrappedValue, item.id == id {
                content(item)
            }
        }
        #else
        self
        #endif
    }
}
