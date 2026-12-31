import SwiftUI
import YishiCore

/// The end of a session in whole minutes of its length.
struct SessionEndPicker: View {
    @Environment(\.calendar) private var calendar
    let start: Date
    let range: ClosedRange<Date>
    @Binding var end: Date

    /// The system picker sets the seconds to zero. The seconds of the start keep the length at whole minutes,
    /// so 13:00 to 14:45 is always 1 hour and 45 minutes.
    static func end(picked: Date, start: Date, range: ClosedRange<Date>) -> Date {
        let seconds = start.timeIntervalSinceReferenceDate - minute(of: start).timeIntervalSinceReferenceDate
        return min(max(minute(of: picked).addingTimeInterval(seconds), range.lowerBound), range.upperBound)
    }

    private static func minute(of date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    var body: some View {
        DatePicker(
            String(localized: "End", bundle: .module),
            selection: Binding { end } set: { picked in
                let chosen = Self.end(picked: picked, start: start, range: range)
                if chosen != end { end = chosen }
            },
            in: Self.minute(of: range.lowerBound)...range.upperBound,
            displayedComponents: calendar.isDate(start, inSameDayAs: range.upperBound) ? .hourAndMinute : [.date, .hourAndMinute]
        )
        #if os(macOS)
        .datePickerStyle(.stepperField)
        #endif
        .accessibilityIdentifier("session-end")
    }
}

/// The rows that the end time sheet and the details of a session share.
struct SessionTimeRow: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        LabeledContent {
            Text(verbatim: value).monospacedDigit()
        } label: {
            Text(title, bundle: .module)
        }
    }

    static func start(_ session: FocusSession, end: Date, calendar: Calendar) -> Self {
        let start = session.startedAt
        return Self(
            title: "Start",
            value: calendar.isDate(start, inSameDayAs: end)
                ? FocusText.time(start, calendar: calendar)
                : start.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        )
    }

    static func length(_ session: FocusSession) -> Self {
        Self(title: "Length", value: ScheduleFormatting.duration(session.actualSeconds))
    }
}

/// Where a forgotten timer really ended.
struct SessionEndSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    let overrun: LongOverrun
    let onRecord: (Date) -> Void
    @State private var end: Date

    init(overrun: LongOverrun, onRecord: @escaping (Date) -> Void) {
        self.overrun = overrun
        self.onRecord = onRecord
        _end = State(initialValue: overrun.session.endedAt)
    }

    private var title: Text { Text("Choose End Time", bundle: .module) }
    private var cancel: some View {
        Button {
            dismiss()
        } label: {
            Text("Cancel", bundle: .module)
                #if os(macOS)
                .foregroundStyle(Color.primary)
                #endif
        }
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("session-end-cancel")
    }
    private var record: some View {
        Button(String(localized: "Record", bundle: .module)) { onRecord(end) }
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("session-end-record")
    }

    var body: some View {
        #if os(macOS)
        // The menu bar panel is 320 points wide, and the sheet has to fit into it.
        VStack(spacing: 0) {
            SessionHeader(title: title) { cancel } trailing: { record }
            form
        }
        .frame(width: 300)
        #else
        NavigationStack {
            form
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { cancel }
                    ToolbarItem(placement: .confirmationAction) { record }
                }
        }
        #endif
    }

    private var picker: some View {
        SessionEndPicker(start: overrun.session.startedAt, range: overrun.endRange, end: $end)
    }

    private var form: some View {
        FittedForm {
            Section {
                Text(verbatim: overrun.session.taskTitle).font(.headline).lineLimit(2)
                SessionTimeRow.start(overrun.session, end: overrun.session.endedAt, calendar: calendar)
                #if os(iOS)
                // The wheel is wider than a row of the smallest iPhone and would push its own label out of line.
                VStack(alignment: .leading, spacing: 0) {
                    Text("End", bundle: .module).accessibilityHidden(true)
                    picker.labelsHidden().datePickerStyle(.wheel).frame(minWidth: 0, maxWidth: .infinity)
                }
                #else
                picker
                #endif
                SessionTimeRow.length(overrun.session.ending(.at(end)))
                    .accessibilityIdentifier("session-length")
            }
        }
    }
}

#if os(macOS)
/// The title of a small sheet or popover, between its buttons.
struct SessionHeader<Leading: View, Trailing: View>: View {
    let title: Text
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ZStack {
            title.font(.headline).accessibilityAddTraits(.isHeader)
            HStack {
                leading
                Spacer()
                trailing
            }
        }
        .padding([.horizontal, .top], 16)
    }
}

extension SessionHeader where Leading == EmptyView {
    init(title: Text, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, leading: { EmptyView() }, trailing: trailing)
    }
}
#endif

/// A grouped form that makes its sheet or popover as high as its rows.
struct FittedForm<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 320

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                #if os(macOS)
                geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
                #else
                // The sheet adds the bottom safe area itself.
                geometry.contentSize.height + geometry.contentInsets.top
                #endif
            } action: { _, new in
                if new > 0 { height = new.rounded(.up) }
            }
            .scrollBounceBehavior(.basedOnSize)
            #if os(macOS)
            .scrollContentBackground(.hidden)
            .frame(height: height)
            #else
            .contentMargins(.top, 12, for: .scrollContent)
            .listSectionSpacing(.compact)
            .presentationDetents([.height(height), .large])
            #endif
    }
}
