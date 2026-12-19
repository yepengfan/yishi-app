#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import YishiCore

struct ScheduleEventDetail: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    #if os(iOS)
    @Environment(\.openURL) private var openURL
    @State private var calendarHandoffFailed = false
    #endif

    let event: CalendarEvent
    let loadDetails: (CalendarEvent) async -> CalendarEventDetails?
    let onClose: () -> Void
    @State private var details: CalendarEventDetails?

    var body: some View {
        List {
            title
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            Section { detailRows }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { actions }
        #if os(macOS)
        .listStyle(.inset)
        .frame(width: 350, height: 288)
        #else
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .contentMargins(.top, 0, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 38)
        #endif
        .task(id: event.occurrenceID) {
            details = nil
            let updated = await loadDetails(event)
            guard !Task.isCancelled else { return }
            details = updated
        }
    }

    private var title: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(YishiPalette.scheduleCalendarTint(event))
                .frame(width: 4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("schedule-event-detail")
                Text(dateAndTime)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("schedule-event-datetime")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var detailRows: some View {
        if let recurrence = details?.recurrence {
            let repeatLabel = recurrence.label(calendar: calendar, locale: locale)
            Label(repeatLabel, systemImage: "repeat")
                .accessibilityLabel(Text("Repeat", bundle: .module))
                .accessibilityValue(repeatLabel)
                .accessibilityIdentifier("schedule-event-repeat")
        }
        if let location = details?.location {
            Label(location, systemImage: "location")
                .accessibilityLabel(Text("Location", bundle: .module))
                .accessibilityValue(location)
                .accessibilityIdentifier("schedule-event-location")
        }
        Label {
            HStack(spacing: 6) {
                Circle().fill(YishiPalette.scheduleCalendarTint(event))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(event.calendarTitle)
            }
        } icon: {
            Image(systemName: "calendar")
        }
        .accessibilityLabel(Text("Calendar", bundle: .module))
        .accessibilityValue(event.calendarTitle)
        .accessibilityIdentifier("schedule-event-calendar")
        if event.availability == .free {
            Label { Text("Free", bundle: .module) } icon: { Image(systemName: "clock") }
                .accessibilityIdentifier("schedule-event-free-marker")
        }
        if let notes = details?.notes {
            Label {
                Text(verbatim: notes)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } icon: {
                Image(systemName: "note.text")
            }
            .accessibilityLabel(Text("Notes", bundle: .module))
            .accessibilityValue(notes)
            .accessibilityIdentifier("schedule-event-notes")
        }
    }

    @ViewBuilder
    private var actions: some View {
        #if os(macOS)
        HStack {
            if let calendarURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                Button {
                    NSWorkspace.shared.openApplication(at: calendarURL, configuration: .init())
                } label: {
                    Text("Open Calendar", bundle: .module).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("schedule-open-calendar")
            }
            Button(role: .close, action: onClose)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("schedule-detail-done")
        }
        .padding(12)
        #else
        if !calendarHandoffFailed,
           let url = Self.calendarURL(for: event.startDate), UIApplication.shared.canOpenURL(url) {
            Button {
                openURL(url) { accepted in calendarHandoffFailed = !accepted }
            } label: {
                Text("Open in Calendar", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("schedule-open-calendar")
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        #endif
    }

    nonisolated static func calendarURL(for date: Date) -> URL? {
        // Calendar's long-standing calshow scheme is undocumented. Check for a handler before offering it.
        URL(string: "calshow:\(Int(date.timeIntervalSinceReferenceDate.rounded(.down)))")
    }

    private var dateAndTime: String {
        var displayCalendar = calendar
        displayCalendar.timeZone = timeZone
        let dateFormat = Date.FormatStyle(locale: locale, calendar: displayCalendar, timeZone: timeZone)
            .weekday(.abbreviated).month(.abbreviated).day()
        let start = event.startDate.formatted(dateFormat)
        if event.isAllDay {
            let last = displayCalendar.date(byAdding: .day, value: -1, to: event.endDate) ?? event.startDate
            var interval = Date.IntervalFormatStyle().month(.abbreviated).day().locale(locale)
            interval.calendar = displayCalendar
            interval.timeZone = timeZone
            let dates = last > event.startDate ? interval.format(event.startDate..<last) : start
            let allDay = String(localized: "All day", bundle: .module)
            return String(localized: "\(dates) · \(allDay)", bundle: .module)
        }
        let time = ScheduleFormatting.timeRange(event.startDate, event.endDate, calendar: displayCalendar)
        return displayCalendar.isDate(event.startDate, inSameDayAs: event.endDate)
            ? String(localized: "\(start) · \(time)", bundle: .module) : time
    }
}

extension CalendarEventRepeat {
    func label(calendar: Calendar, locale: Locale) -> String {
        switch self {
        case .interval(let frequency, let count):
            let units: TaskRepeatFrequency = switch frequency {
            case .daily: .day
            case .weekly: .week
            case .monthly: .month
            case .yearly: .year
            }
            return units.intervalLabel(count, locale: locale)
        case .weekly(let interval, let weekdays):
            let days = TaskRepeatFormatting.weekdays(calendar: calendar).filter(weekdays.contains)
            return TaskRepeatFormatting.weeklyLabel(interval: interval, days: days, locale: locale)
        case .custom:
            return String(localized: LocalizedStringResource("Custom repeat", locale: locale,
                                                             bundle: .atURL(Bundle.module.bundleURL)))
        }
    }
}
