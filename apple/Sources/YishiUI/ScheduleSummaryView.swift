import SwiftUI
import YishiCore

struct ScheduleSummaryView: View {
    let model: ScheduleDay
    let authorization: CalendarAuthorizationState
    let isFuture: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            metric(
                title: Text("Calendar", bundle: .module),
                duration: authorization == .fullAccess ? ScheduleFormatting.calendarDuration(model.scheduledSeconds) : nil,
                segments: model.busyEvents.map {
                    Segment(seconds: $0.interval.duration, color: YishiPalette.scheduleCalendarTint($0.event))
                }
            )
            .accessibilityIdentifier("schedule-calendar-summary")
            if isFuture {
                Spacer(minLength: 0)
                    .frame(maxWidth: .infinity)
            } else {
                spent
            }
        }
    }

    private var spent: some View {
        metric(
            title: Text("Timed", bundle: .module),
            duration: ScheduleFormatting.duration(model.spentSeconds),
            segments: model.tasks.enumerated().map { index, task in
                Segment(seconds: task.spentSeconds, color: YishiPalette.focus.opacity(max(0.4, 1 - Double(index) * 0.15)))
            }
        )
        .accessibilityIdentifier("schedule-timed-summary")
    }

    private struct Segment {
        let seconds: TimeInterval
        let color: Color
    }

    private func metric(title: Text, duration: String?, segments: [Segment]) -> some View {
        let total = segments.reduce(0) { $0 + $1.seconds }
        return VStack(alignment: .leading, spacing: 4) {
            title
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            if let duration {
                Text(duration)
                    .font(.title2.weight(.semibold).monospacedDigit())
            } else {
                Text("Unavailable", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geometry in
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

public enum ScheduleFormatting {
    static func calendarDuration(_ seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        guard seconds == 0 else { return duration(seconds, locale: locale) }
        return Duration.seconds(0).formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
    }

    public static func duration(
        _ seconds: TimeInterval, width: Duration.UnitsFormatStyle.UnitWidth = .abbreviated,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let roundedSeconds = seconds < 60 ? Int(seconds.rounded(.down)) : Int(seconds / 60) * 60
        let units: Set<Duration.UnitsFormatStyle.Unit> = roundedSeconds < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(roundedSeconds).formatted(.units(allowed: units, width: width).locale(locale))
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
