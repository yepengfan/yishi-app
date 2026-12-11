import Foundation
import SwiftUI
import YishiCore

/// Pure SwiftUI diagonal stripe pattern clipped inside busy calendar blocks (zero Canvas).
struct DiagonalHatchShape: Shape {
    var spacing: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0, spacing > 0 else { return path }

        let totalSpan = rect.width + rect.height
        var offset: CGFloat = -rect.height
        while offset <= totalSpan {
            path.move(to: CGPoint(x: offset, y: rect.height))
            path.addLine(to: CGPoint(x: offset + rect.height, y: 0))
            offset += spacing
        }
        return path
    }
}

/// Deterministic tabular formatters and tick generators for the calendar-aware focus ribbon and Braun dial.
enum CalendarRibbonFormatter {
    static func formatTime(_ date: Date, calendar: Calendar = .current) -> String {
        FocusText.time(date, calendar: calendar)
    }

    static func formatTimeRange(
        start: Date,
        durationSeconds: TimeInterval,
        calendar: Calendar = .current
    ) -> String {
        let end = start.addingTimeInterval(max(60, durationSeconds))
        return FocusText.timeRange(start, end, calendar: calendar)
    }

    /// Formats concise single-line readout text with key numbers FIRST so overlap and buffer
    /// minutes never truncate even for long meeting titles.
    static func readoutText(
        start: Date,
        durationSeconds: TimeInterval,
        evaluation: LoupeWindowEvaluation,
        calendar: Calendar = .current
    ) -> String {
        let range = formatTimeRange(start: start, durationSeconds: durationSeconds, calendar: calendar)
        switch evaluation {
        case .conflict(let eventTitle, _, let overlapMinutes):
            return String(localized: "\(range) · \(FocusText.compactMinutes(overlapMinutes)) overlap · \(eventTitle)", bundle: .module)
        case .free(let bufferMinutesAfter, let nextEventStart):
            if let buffer = bufferMinutesAfter {
                if buffer > 0 {
                    return String(localized: "\(range) · Free · \(FocusText.compactMinutes(buffer)) buffer", bundle: .module)
                }
                if let nextEventStart {
                    return String(localized: "\(range) · Ends at your \(formatTime(nextEventStart, calendar: calendar)) event", bundle: .module)
                }
                return String(localized: "\(range) · Free until the next event", bundle: .module)
            }
            return String(localized: "\(range) · Free · No later events", bundle: .module)
        case .past(let matchedSession, let matchedEventTitle):
            if let session = matchedSession {
                let mins = max(1, session.roundedActualMinutes)
                return String(localized: "\(range) · \(FocusText.compactMinutes(mins)) focused · \(session.taskTitle)", bundle: .module)
            }
            if let matchedEventTitle {
                return String(localized: "\(range) · Event · \(matchedEventTitle)", bundle: .module)
            }
            return String(localized: "\(range) · No focus recorded", bundle: .module)
        }
    }

    /// Generates all whole-hour timestamps within `bounds`.
    static func hourTicks(in bounds: ClosedRange<Date>, calendar: Calendar = .current) -> [Date] {
        let lowerHour = floorToHour(bounds.lowerBound, calendar: calendar)
        var cursor = lowerHour < bounds.lowerBound
            ? (calendar.date(byAdding: .hour, value: 1, to: lowerHour) ?? lowerHour.addingTimeInterval(3600))
            : lowerHour
        var ticks: [Date] = []
        while cursor <= bounds.upperBound {
            ticks.append(cursor)
            guard let next = calendar.date(byAdding: .hour, value: 1, to: cursor) else { break }
            cursor = next
        }
        return ticks
    }

    /// Generates 15-minute and 30-minute sub-hour ticks (excluding whole hours) inside `bounds`.
    static func subHourTicks(
        in bounds: ClosedRange<Date>,
        calendar: Calendar = .current
    ) -> [(date: Date, isHalfHour: Bool)] {
        let startHour = floorToHour(bounds.lowerBound, calendar: calendar)
        var cursor = startHour
        var result: [(Date, Bool)] = []
        while cursor <= bounds.upperBound {
            let minute = calendar.component(.minute, from: cursor)
            if cursor >= bounds.lowerBound && minute != 0 {
                result.append((cursor, minute == 30))
            }
            guard let next = calendar.date(byAdding: .minute, value: 15, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    private static func floorToHour(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        return calendar.date(from: comps) ?? date
    }
}
