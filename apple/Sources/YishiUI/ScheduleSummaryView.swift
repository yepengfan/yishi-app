import SwiftUI
import YishiCore

struct ScheduleSummaryView: View {
    let model: ScheduleDay
    let authorization: CalendarAuthorizationState
    let isFuture: Bool
    let showsBreakdownButton: Bool
    let onBreakdown: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            metric(
                title: Text("Calendar", bundle: .module),
                duration: authorization == .fullAccess ? model.scheduledSeconds : nil,
                segments: model.busyEvents.map {
                    Segment(seconds: $0.interval.duration, color: YishiPalette.scheduleCalendarTint($0.event))
                },
                disclosure: false
            )
            if isFuture {
                Spacer(minLength: 0)
                    .frame(maxWidth: .infinity)
            } else {
                if showsBreakdownButton {
                    Button(action: onBreakdown) {
                        spent
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("schedule-timed")
                } else {
                    spent
                }
            }
        }
    }

    private var spent: some View {
        metric(
            title: Text("Timed", bundle: .module),
            duration: model.spentSeconds,
            segments: model.tasks.enumerated().map { index, task in
                Segment(seconds: task.spentSeconds, color: YishiPalette.focus.opacity(max(0.4, 1 - Double(index) * 0.15)))
            },
            disclosure: showsBreakdownButton
        )
    }

    private struct Segment {
        let seconds: TimeInterval
        let color: Color
    }

    private func metric(title: Text, duration: TimeInterval?, segments: [Segment], disclosure: Bool) -> some View {
        let total = segments.reduce(0) { $0 + $1.seconds }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                title
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                if disclosure {
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            if let duration {
                Text(ScheduleFormatting.duration(duration))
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary)
                .clipShape(Capsule())
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

enum ScheduleFormatting {
    static func duration(_ seconds: TimeInterval) -> String {
        let roundedSeconds = seconds < 60 ? Int(seconds.rounded(.down)) : Int(seconds / 60) * 60
        let units: Set<Duration.UnitsFormatStyle.Unit> = roundedSeconds < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(roundedSeconds).formatted(.units(allowed: units, width: .abbreviated))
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
