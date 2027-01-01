import Foundation
import YishiCore

/// Words of the replay page for one minute.
struct DayReplayText {
    let replay: DayReplay
    var locale = Locale.autoupdatingCurrent

    private func string(_ resource: String.LocalizationValue) -> String { String(localized: resource, bundle: .module) }

    private func duration(_ seconds: TimeInterval) -> String { ScheduleFormatting.duration(seconds, locale: locale) }

    func clock(at minute: Double) -> String {
        // The clock turns over with the picture, not with the rounding of a fraction of a second.
        FocusText.time(replay.date(at: (min(minute, replay.length) + 1e-6).rounded(.down)), calendar: replay.calendar)
    }

    func isFinished(at minute: Double) -> Bool { minute >= replay.length }

    func title(at minute: Double) -> String {
        guard !isFinished(at: minute) else {
            return string("Focused for \(duration(replay.totals.focusSeconds))")
        }
        let span = replay.span(at: minute)
        switch span.kind {
        case .focus, .overtime, .meeting: return span.title ?? ""
        case .sleep: return string("Asleep")
        case .rest: return string("Resting")
        }
    }

    func detail(at minute: Double) -> String {
        guard !isFinished(at: minute) else { return summary }
        let span = replay.span(at: minute)
        let kind: String
        switch span.kind {
        case .focus: kind = string("Focus")
        case .overtime: kind = string("Overrun")
        case .meeting: kind = string("Meeting")
        case .sleep, .rest: return ""
        }
        let range = FocusText.timeRange(
            replay.date(at: span.record.lowerBound), replay.date(at: span.record.upperBound), calendar: replay.calendar
        )
        return "\(kind) · \(range)"
    }

    private var summary: String {
        let totals = replay.totals
        var parts = [string("\(totals.focusCount) focus sessions")]
        if totals.meetingSeconds > 0 { parts.append(string("Meetings \(duration(totals.meetingSeconds))")) }
        if totals.sleepSeconds > 0 { parts.append(string("Sleep \(duration(totals.sleepSeconds))")) }
        return parts.joined(separator: " · ")
    }

    /// One spoken sentence for the picture.
    func scene(at minute: Double) -> String {
        guard !isFinished(at: minute) else {
            let title = title(at: minute)
            // A short unit can end with a full stop, as "35 min." does in Australia.
            return "\(title)\(title.hasSuffix(".") ? "" : ".") \(summary)"
        }
        let span = replay.span(at: minute), time = clock(at: minute), title = span.title ?? ""
        switch span.kind {
        case .focus: return string("\(time), focusing at the desk: \(title)")
        case .overtime: return string("\(time), still focusing at the desk after the planned time: \(title)")
        case .meeting: return string("\(time), in a meeting at the desk: \(title)")
        case .sleep: return string("\(time), asleep in bed")
        case .rest: return string("\(time), resting")
        }
    }
}
