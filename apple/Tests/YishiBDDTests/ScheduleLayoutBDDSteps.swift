import Foundation
import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
enum ScheduleLayoutBDDSteps {
    static func register(on registry: GherkinStepRegistry<YishiBDDWorld>) throws {
        try registry.register("a day with 4 calendar hours and 6 h 30 min of focus") { world, _ in
            world.scheduleHeadings.append((day(world, calendarMinutes: 240, focusMinutes: 390), false))
        }
        try registry.register("a day with 6 h 30 min of calendar events and 6 h 3 min of focus") { world, _ in
            world.scheduleHeadings.append((day(world, calendarMinutes: 390, focusMinutes: 363), false))
        }
        try registry.register("a day without records and a future day") { world, _ in
            let empty = day(world, calendarMinutes: 0, focusMinutes: 0)
            world.scheduleHeadings += [(empty, false), (empty, true)]
        }
        try registry.register("their Schedule headings have the same height on every iPhone width and on Mac") { world, _ in
            for width: CGFloat in [320, 375, 390, 402, 430, 1000] {
                for language in ["en", "zh-Hans"] {
                    let heights = world.scheduleHeadings.map { heading in
                        height(ScheduleSummaryView(model: heading.day, authorization: .fullAccess, isFuture: heading.isFuture)
                            .padding(.horizontal, 16).frame(width: width)
                            .environment(\.locale, Locale(identifier: language)))
                    }
                    #expect(Set(heights).count == 1, "\(language) \(width): \(heights)")
                }
            }
        }
        try registry.register("a completed session of 24 minutes and 59 seconds") { world, _ in
            world.recordedSessions = [session(from: world.clock.now(), seconds: 24 * 60 + 59)]
        }
        try registry.register("its block on the timeline has room for the title and the time range") { world, _ in
            let block = try #require(world.recordedSessions.first)
            let points = block.endedAt.timeIntervalSince(block.startedAt) / 3600 * 96
            let shown = try pixels(ScheduleBlockLabel(title: "Review", timeRange: "11:29 - 11:54 am", height: points), points)
            let titleOnly = try pixels(ScheduleBlockLabel(title: "Review", timeRange: "", height: points), points)
            #expect(shown != titleOnly)
        }
    }

    private static func height(_ view: some View) -> CGFloat? {
        var height: CGFloat?
        ImageRenderer(content: view).render { size, _ in height = size.height }
        return height
    }

    private static func pixels(_ label: ScheduleBlockLabel, _ height: CGFloat) throws -> Data {
        let image = try #require(ImageRenderer(content: label.frame(width: 160, height: height)).cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private static func day(_ world: YishiBDDWorld, calendarMinutes: Double, focusMinutes: Double) -> ScheduleDay {
        let end = world.clock.now()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let event = CalendarEvent(
            id: "busy", title: "Review", startDate: calendar.startOfDay(for: end),
            endDate: calendar.startOfDay(for: end).addingTimeInterval(calendarMinutes * 60), isAllDay: false,
            availability: .busy, participationStatus: .accepted, calendarID: "calendar", calendarTitle: "Work",
            accountName: "Apple", sourceKind: .apple
        )
        return ScheduleDay(
            day: end, now: end.addingTimeInterval(86_400), calendar: calendar, events: calendarMinutes > 0 ? [event] : [],
            sessions: focusMinutes > 0 ? [session(from: calendar.startOfDay(for: end), seconds: focusMinutes * 60)] : [],
            activeSession: nil
        )
    }

    private static func session(from start: Date, seconds: TimeInterval) -> FocusSession {
        FocusSession(
            taskID: UUID(), taskTitle: "Review", startedAt: start, endedAt: start.addingTimeInterval(seconds),
            plannedSeconds: 1500, actualSeconds: seconds, outcome: .completed
        )
    }
}
