import Foundation
import YishiCore

/// Concise zero-DateFormatter formatting helpers for Planning radar callouts, rows, and add/edit previews.
enum PlanningFormatting {
    static func deadlineLabel(for deadline: Date?, relativeTo now: Date) -> String {
        guard let deadline else { return "无 DDL" }
        let seconds = deadline.timeIntervalSince(now)
        if seconds <= 0 {
            return "已逾期"
        }

        let calendar = Calendar.current
        if calendar.isDate(deadline, inSameDayAs: now) {
            return "今天 \(timeString(for: deadline, calendar: calendar)) 截"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(deadline, inSameDayAs: tomorrow) {
            return "明天 \(timeString(for: deadline, calendar: calendar)) 截"
        }
        let days = max(1, Int(ceil(seconds / 86_400)))
        if days <= 10 {
            return "\(days) 天后截"
        }
        let comps = calendar.dateComponents([.month, .day], from: deadline)
        return "\(comps.month ?? 1)/\(comps.day ?? 1) 截"
    }

    static func durationLabel(minutes: Int) -> String {
        "约 \(max(1, minutes))m"
    }

    static func actualDurationLabel(minutes: Double) -> String {
        let rounded = Int(minutes.rounded())
        return rounded > 0 ? "实测 \(rounded)m" : "未计时"
    }

    static func completedAtLabel(for completedAt: Date?, relativeTo now: Date) -> String {
        guard let completedAt else { return "已完成" }
        let elapsed = now.timeIntervalSince(completedAt)
        if elapsed < 120 {
            return "刚刚"
        }

        let calendar = Calendar.current
        if calendar.isDate(completedAt, inSameDayAs: now) {
            let time = completedAt.formatted(
                Date.VerbatimFormatStyle(
                    format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
                    timeZone: calendar.timeZone,
                    calendar: calendar
                )
            )
            return "今天 \(time)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(completedAt, inSameDayAs: yesterday) {
            return "昨天"
        }
        return completedAt.formatted(
            Date.VerbatimFormatStyle(
                format: "\(month: .defaultDigits)/\(day: .defaultDigits)",
                timeZone: calendar.timeZone,
                calendar: calendar
            )
        )
    }

    static func importanceTierLabel(for score: Double) -> String {
        if score >= 0.75 {
            return "核心重要"
        }
        if score >= TaskItem.importanceThreshold {
            return "重要"
        }
        return "常规"
    }

    static func quadrantPreviewLabel(for quadrant: EisenhowerQuadrant) -> String {
        switch quadrant {
        case .q1: "Q1 · 逼近红线"
        case .q2: "Q2 · 从容推进"
        case .q3: "Q3 · 临期琐事"
        case .q4: "Q4 · 以后再说"
        }
    }

    static func nextKicker(for evaluation: PlannedTaskEvaluation) -> String {
        switch evaluation.quadrant {
        case .q1:
            return evaluation.slackStatus == .overdue
                ? "NEXT #1 · 已逾期优先"
                : "NEXT #1 · 防滑落优先"
        case .q2:
            return "NEXT #1 · Q2 从容推进"
        case .q3:
            return "NEXT #1 · 临期可清"
        case .q4:
            return "NEXT #1 · 顺位首选"
        }
    }

    private static func timeString(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let hourText = hour < 10 ? "0\(hour)" : "\(hour)"
        let minuteText = minute < 10 ? "0\(minute)" : "\(minute)"
        return "\(hourText):\(minuteText)"
    }
}
