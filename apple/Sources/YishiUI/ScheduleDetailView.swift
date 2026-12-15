#if os(macOS)
import AppKit
#else
import EventKitUI
#endif
import SwiftUI
import YishiCore

enum ScheduleDetail: Identifiable {
    enum Route: Hashable {
        case event(CalendarEvent.OccurrenceID, inInspector: Bool)
        case focus(UUID)
    }

    case event(CalendarEvent, inInspector: Bool)
    case focus(ScheduleDay.Focus)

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
    let canOpenCalendar: Bool
    let onOpenTask: (UUID) -> Void
    let onOpenEvent: (CalendarEvent) -> Void
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch detail {
                case .focus(let block): focus(block)
                case .event(let event, _): eventDetails(event)
                }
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

    private func eventDetails(_ event: CalendarEvent) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(event.title)
                .font(.title3.bold())
                .accessibilityIdentifier("schedule-event-detail")
            Text(ScheduleFormatting.timeRange(event.startDate, event.endDate))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Label(event.calendarTitle, systemImage: "calendar")
            if event.availability == .free {
                Text("Free", bundle: .module)
                    .accessibilityIdentifier("schedule-event-free-marker")
            }
            if canOpenCalendar {
                #if os(macOS)
                Button(String(localized: "Open Calendar", bundle: .module)) { onOpenEvent(event) }
                    .buttonStyle(.borderedProminent)
                #else
                Button(String(localized: "Open in Calendar", bundle: .module)) { onOpenEvent(event) }
                    .buttonStyle(.borderedProminent)
                #endif
            }
        }
    }

    static func label(for status: ScheduleDay.Focus.Status) -> String {
        switch status {
        case .completed: String(localized: "Completed", bundle: .module)
        case .stoppedEarly: String(localized: "Stopped Early", bundle: .module)
        case .overrun: String(localized: "Overrun", bundle: .module)
        case .running: String(localized: "Running", bundle: .module)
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

#if os(macOS)
enum ScheduleSystemCalendar {
    static func open() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
    }
}
#else
struct ScheduleSystemEventPresentation: Identifiable {
    let id = UUID()
    let event: EKEvent
}

struct ScheduleSystemEventView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let event: EKEvent

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = EKEventViewController()
        controller.event = event
        controller.allowsEditing = false
        controller.allowsCalendarPreview = false
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, EKEventViewDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) { self.dismiss = dismiss }

        nonisolated func eventViewController(
            _ controller: EKEventViewController, didCompleteWith action: EKEventViewAction
        ) {
            Task { @MainActor in dismiss() }
        }
    }
}
#endif
