import CoreGraphics
import Foundation
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct ScheduleSummaryViewTests {
    @Test
    func aMetricWithNoTimeStillShowsItsTrack() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let empty = ScheduleDay(day: now, now: now, calendar: calendar, events: [], sessions: [], activeSession: nil)
        let renderer = ImageRenderer(
            content: ScheduleSummaryView(model: empty, authorization: .fullAccess, isFuture: false).frame(width: 360)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let alphas = try bottomRowAlphas(image)
        // Calendar and Timed each end in a 4 pt capsule track, empty or not.
        #expect(alphas[image.width / 4] > 0, "The Calendar track is missing: \(alphas[image.width / 4]).")
        #expect(alphas[image.width * 3 / 4] > 0, "The Timed track is missing: \(alphas[image.width * 3 / 4]).")
    }

    /// A swipe to another day must not move the timeline, so the numbers of a day never change the height.
    /// The Mac draws every text size alike, so the narrow widths stand in for larger text there.
    @Test(arguments: ["en", "zh-Hans"], ScheduleHeadingDays.widths)
    func everyDayHasTheSameHeadingHeight(language: String, width: CGFloat) throws {
        let sizes: [DynamicTypeSize] = ScheduleHeadingDays.deviceWidths.contains(width) ? [.large, .accessibility5] : [.large]
        for size in sizes {
            let heights = try ScheduleHeadingDays.all.map { day in
                try day.height(width: width, language: language, size: size)
            }
            #expect(Set(heights).count == 1, "\(language) \(width) \(size): \(heights)")
        }
    }

    /// The alpha of each pixel two points above the bottom edge, inside the tracks.
    private func bottomRowAlphas(_ image: CGImage) throws -> [UInt8] {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // Bitmap rows start at the top of the image.
        let row = height - 1 - 2
        return (0..<width).map { pixels[(row * width + $0) * 4 + 3] }
    }
}

/// Days with short, long and missing totals, drawn as the heading of the Schedule page.
@MainActor
struct ScheduleHeadingDays {
    let model: ScheduleDay
    var authorization = CalendarAuthorizationState.fullAccess
    var isFuture = false

    /// The iPhone widths and a Mac window.
    nonisolated static let deviceWidths: [CGFloat] = [320, 375, 390, 402, 430, 1000]
    /// Narrower ones too, where the heading changes from one line to two and then to smaller text.
    nonisolated static let widths = deviceWidths + stride(from: 200, to: 370, by: 20)

    static let all: [ScheduleHeadingDays] = [
        day(calendarMinutes: 0, focusMinutes: 0),
        day(calendarMinutes: 240, focusMinutes: 390),
        day(calendarMinutes: 390, focusMinutes: 363),
        day(calendarMinutes: 1439, focusMinutes: 1439),
        // Two full calendars side by side add up to more than a day.
        day(calendarMinutes: 2 * 1439, focusMinutes: 25),
        day(calendarMinutes: 45, focusMinutes: 0, runningSeconds: 42),
        day(calendarMinutes: 45, focusMinutes: 600, runningSeconds: 754),
        day(calendarMinutes: 0, focusMinutes: 390, authorization: .denied),
        day(calendarMinutes: 0, focusMinutes: 0, isFuture: true),
        day(calendarMinutes: 1439, focusMinutes: 0, isFuture: true)
    ]

    func height(width: CGFloat, language: String, size: DynamicTypeSize) throws -> CGFloat {
        let renderer = ImageRenderer(
            content: ScheduleSummaryView(model: model, authorization: authorization, isFuture: isFuture)
                .padding(.horizontal, 16)
                .frame(width: width)
                .environment(\.locale, Locale(identifier: language))
                .dynamicTypeSize(size)
        )
        var height: CGFloat?
        renderer.render { size, _ in height = size.height }
        return try #require(height)
    }

    private static func day(
        calendarMinutes: Double, focusMinutes: Double, runningSeconds: Double? = nil,
        authorization: CalendarAuthorizationState = .fullAccess, isFuture: Bool = false
    ) -> ScheduleHeadingDays {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let start = Date(timeIntervalSince1970: 1_765_152_000)
        let now = isFuture ? start.addingTimeInterval(-3600) : start.addingTimeInterval(86_399)
        let events = stride(from: calendarMinutes, to: 0, by: -1439).enumerated().map { index, minutes in
            CalendarEvent(
                id: "\(index)", title: "Review", startDate: start,
                endDate: start.addingTimeInterval(min(minutes, 1439) * 60), availability: .busy,
                participationStatus: .accepted, calendarID: "\(index)", calendarTitle: "Work",
                accountName: "Apple", sourceKind: .apple
            )
        }
        let session = FocusSession(
            taskID: UUID(), taskTitle: "Review", startedAt: start,
            endedAt: start.addingTimeInterval(max(1, focusMinutes) * 60), plannedSeconds: 1500,
            actualSeconds: focusMinutes * 60, outcome: .completed
        )
        let active = runningSeconds.map { seconds in
            ActiveSessionContext(
                taskID: UUID(), taskTitle: "Running", startedAt: now.addingTimeInterval(-seconds), plannedSeconds: 1500,
                lastResumedAt: now.addingTimeInterval(-seconds)
            )
        }
        let model = ScheduleDay(
            day: start, now: now, calendar: calendar, events: events,
            sessions: focusMinutes > 0 ? [session] : [], activeSession: active
        )
        return ScheduleHeadingDays(model: model, authorization: authorization, isFuture: isFuture)
    }
}
