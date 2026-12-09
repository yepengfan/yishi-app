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
    static func formatHHmm(_ date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let hourText = hour < 10 ? "0\(hour)" : "\(hour)"
        let minuteText = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(hourText):\(minuteText)"
    }

    static func formatTimeRange(
        start: Date,
        durationSeconds: TimeInterval,
        calendar: Calendar = .current
    ) -> String {
        let end = start.addingTimeInterval(max(60, durationSeconds))
        return "\(formatHHmm(start, calendar: calendar))-\(formatHHmm(end, calendar: calendar))"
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
            return "\(range) · 撞会 \(overlapMinutes)m · \(eventTitle)"
        case .free(let bufferMinutesAfter, let nextEventStart):
            if let buffer = bufferMinutesAfter {
                if buffer > 0 {
                    return "\(range) · 可专注 · 余 \(buffer)m 缓冲"
                }
                if let nextEventStart {
                    return "\(range) · 贴合 \(formatHHmm(nextEventStart, calendar: calendar)) 日程"
                }
                return "\(range) · 可专注 · 刚好衔接日程"
            }
            return "\(range) · 可专注 · 之后无日程"
        case .past(let matchedSession, let matchedEventTitle):
            if let session = matchedSession {
                let mins = max(1, session.roundedActualMinutes)
                return "\(range) · 实测 \(mins)m · \(session.taskTitle)"
            }
            if let matchedEventTitle {
                return "\(range) · 日程 · \(matchedEventTitle)"
            }
            return "\(range) · 过去时段 · 无专注记录"
        }
    }

    /// Concise single-line boundary status shown beneath the center timer while idle (`.ready`).
    static func dialBoundaryStatusText(for snapshot: DialMeetingBoundarySnapshot) -> String? {
        if snapshot.isColliding {
            if let title = snapshot.collidingMeetingTitle {
                return "撞会 \(snapshot.overlapMinutes)m · \(title)"
            }
            return "撞会 \(snapshot.overlapMinutes)m"
        }
        if snapshot.isAlignedToBoundary {
            return "贴合日程边界"
        }
        if let buffer = snapshot.bufferMinutesBeforeMeeting {
            return "距日程余 \(buffer)m"
        }
        return nil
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
