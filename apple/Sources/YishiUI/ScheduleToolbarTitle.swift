import SwiftUI

struct ScheduleToolbarTitle: View {
    let day: Date
    let calendar: Calendar
    @Binding var showsDatePicker: Bool
    let onSelect: (Date) -> Void

    var body: some View {
        Button {
            showsDatePicker = true
        } label: {
            titleLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(YishiTab.schedule.title))
        .accessibilityValue(subtitle)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(Text("Go to Date", bundle: .module))
        .accessibilityIdentifier("schedule-date")
        .popover(isPresented: $showsDatePicker, arrowEdge: .top) { datePicker }
    }

    private var titleLabel: some View {
        #if os(macOS)
        let alignment = HorizontalAlignment.leading
        #else
        let alignment = HorizontalAlignment.center
        #endif
        return VStack(alignment: alignment, spacing: 0) {
            title
            subtitleLabel
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(YishiTab.schedule.title)
            .font(.headline)
            .lineLimit(1)
    }

    private var subtitle: Text {
        Text(
            day,
            format: Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.abbreviated).month(.abbreviated).day()
        )
    }

    private var subtitleLabel: some View {
        HStack(spacing: 3) {
            subtitle.monospacedDigit()
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .contentShape(Rectangle())
    }

    private var datePicker: some View {
        DatePicker(
            selection: Binding(get: { day }, set: { selected in
                onSelect(selected)
                showsDatePicker = false
            }),
            displayedComponents: .date
        ) {
            Text("Go to Date", bundle: .module)
        }
        .datePickerStyle(.graphical)
        .labelsHidden()
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .accessibilityIdentifier("schedule-date-picker")
        #if os(iOS)
        .frame(width: 300)
        .presentationCompactAdaptation(.popover)
        #endif
        .padding(12)
    }
}
