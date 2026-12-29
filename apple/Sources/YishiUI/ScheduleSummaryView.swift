import SwiftUI
import YishiCore

/// The heading of the two timeline columns: the name of each one with its total and a bar of its parts.
struct ScheduleSummaryView: View {
    let model: ScheduleDay
    let authorization: CalendarAuthorizationState
    let isFuture: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            columns(stacked: false)
            columns(stacked: true)
        }
        .padding(.leading, ScheduleTimelineView.gutter)
    }

    private func columns(stacked: Bool) -> some View {
        // The bars stay in line when one heading shrinks more than the other.
        HStack(alignment: isFuture ? .top : .bottom, spacing: ScheduleTimelineView.columnGap) {
            column(calendar, stacked: stacked)
                .accessibilityIdentifier("schedule-calendar-summary")
            column(timed, stacked: stacked)
                .accessibilityIdentifier("schedule-timed-summary")
        }
    }

    private var calendar: Metric {
        Metric(
            title: Text("Calendar", bundle: .module),
            total: authorization == .fullAccess
                ? Text(ScheduleFormatting.calendarDuration(model.scheduledSeconds))
                : Text("Unavailable", bundle: .module).font(.subheadline).foregroundStyle(.secondary),
            segments: model.busyEvents.map {
                Segment(seconds: $0.interval.duration, color: YishiPalette.scheduleCalendarTint($0.event))
            }
        )
    }

    /// A future day has no recorded time, so its column has only a name.
    private var timed: Metric {
        Metric(
            title: Text("Timed", bundle: .module),
            total: isFuture ? nil : Text(ScheduleFormatting.duration(model.spentSeconds)),
            segments: model.tasks.enumerated().map { index, task in
                Segment(seconds: task.spentSeconds, color: YishiPalette.focus.opacity(max(0.4, 1 - Double(index) * 0.15)))
            }
        )
    }

    private struct Metric {
        let title: Text
        let total: Text?
        let segments: [Segment]
    }

    private struct Segment {
        let seconds: TimeInterval
        let color: Color
    }

    private func column(_ metric: Metric, stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .leading) {
                // Both columns ask for the width of the wider one, so they always break the same way.
                if !stacked {
                    line(calendar, stacked: false).hidden()
                    line(timed, stacked: false).hidden()
                }
                line(metric, stacked: stacked)
            }
            if metric.total != nil {
                bar(metric.segments)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func line(_ metric: Metric, stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return layout {
            metric.title
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            if let total = metric.total {
                total.font(.headline.monospacedDigit())
            }
        }
        .lineLimit(1)
        // At the largest text sizes a column is narrower than some words, which would break in the middle.
        .minimumScaleFactor(stacked ? 0.5 : 1)
    }

    private func bar(_ segments: [Segment]) -> some View {
        let total = segments.reduce(0) { $0 + $1.seconds }
        return GeometryReader { geometry in
            let gap: CGFloat = 2
            let width = max(0, geometry.size.width - gap * CGFloat(max(0, segments.count - 1)))
            HStack(spacing: gap) {
                if total > 0 {
                    ForEach(segments.indices, id: \.self) { index in
                        let segment = segments[index]
                        Rectangle()
                            .fill(segment.color)
                            .frame(width: width * segment.seconds / total)
                    }
                }
            }
            // Fill the track height even without segments, so an empty metric keeps its track.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.quaternary)
            .clipShape(Capsule())
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

public enum ScheduleFormatting {
    static func calendarDuration(_ seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        guard seconds == 0 else { return duration(seconds, locale: locale) }
        return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
    }

    public static func duration(_ seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        let roundedSeconds = seconds < 60 ? Int(seconds.rounded(.down)) : Int(seconds / 60) * 60
        let units: Set<Duration.UnitsFormatStyle.Unit> = roundedSeconds < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(roundedSeconds).formatted(.units(allowed: units, width: .abbreviated).locale(locale))
    }

    static func timeRange(_ start: Date, _ end: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        if calendar.isDate(start, inSameDayAs: end) {
            return FocusText.timeRange(start, end, calendar: calendar)
        }
        var style = Date.IntervalFormatStyle().month(.abbreviated).day().hour().minute()
        style.locale = calendar.locale ?? .autoupdatingCurrent
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style.format(start..<end)
    }
}
