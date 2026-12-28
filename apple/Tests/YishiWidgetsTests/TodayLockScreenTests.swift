import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiWidgets

@MainActor
@Suite("Today widget on the Lock Screen")
struct TodayLockScreenTests {
    private static let day = Date(timeIntervalSince1970: 1_765_152_000)
    private static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func hour(_ hour: Double) -> Date { Self.day.addingTimeInterval(hour * 3_600) }

    /// Each block is a start hour, its minutes and whether it was stopped early.
    private func day(_ blocks: [(start: Double, minutes: Double, stopped: Bool)], now: Double = 21) -> ScheduleDay {
        let sessions = blocks.map {
            FocusSession(
                taskID: UUID(), taskTitle: "Draft", startedAt: hour($0.start),
                endedAt: hour($0.start).addingTimeInterval($0.minutes * 60), plannedSeconds: 1_500,
                actualSeconds: $0.minutes * 60, outcome: $0.stopped ? .interrupted : .completed
            )
        }
        return ScheduleDay(
            day: hour(now), now: hour(now), calendar: Self.calendar, events: [], sessions: sessions, activeSession: nil
        )
    }

    private var threeSessions: ScheduleDay {
        day([(9, 25, false), (9.7, 5, true), (10.5, 25, false), (13.5, 50, false)])
    }

    // MARK: Texts

    @Test func theLineDropsTheTimeBeforeTheCount() {
        let english = TodayWidgetText(day: threeSessions, locale: Locale(identifier: "en_US"))
        #expect(english.lines == ["3 focus sessions · 1h 45m", "3 focus sessions"])
        let chinese = TodayWidgetText(day: threeSessions, locale: Locale(identifier: "zh_CN"))
        #expect(chinese.lines == ["3 次专注 · 1小时45分钟", "3 次专注"])
        let one = TodayWidgetText(day: day([(9, 25, false)]), locale: Locale(identifier: "en_US"))
        #expect(one.lines == ["1 focus session · 25m", "1 focus session"])
    }

    @Test func aDayWithoutFocusSaysSo() {
        let english = TodayWidgetText(day: day([]), locale: Locale(identifier: "en_US"))
        #expect(english.lines == ["No focus yet today"])
        #expect(english.spoken(isInProgress: false) == "No focus yet today")
        let chinese = TodayWidgetText(day: day([]), locale: Locale(identifier: "zh_CN"))
        #expect(chinese.lines == ["今天还没开始专注"])
    }

    @Test func voiceOverReadsOneSentence() {
        let english = TodayWidgetText(day: threeSessions, locale: Locale(identifier: "en_US"))
        #expect(english.spoken(isInProgress: false) == "Today: 3 focus sessions, 1 hour, 45 minutes in total")
        #expect(english.spoken(isInProgress: true) == "Today: 3 focus sessions, 1 hour, 45 minutes in total, and one in progress")
        let one = TodayWidgetText(day: day([(9, 25, false)]), locale: Locale(identifier: "en_US"))
        #expect(one.spoken(isInProgress: false) == "Today: 1 focus session, 25 minutes in total")
        let chinese = TodayWidgetText(day: threeSessions, locale: Locale(identifier: "zh_CN"))
        #expect(chinese.spoken(isInProgress: true) == "今天 3 次专注，共 1小时45分钟，有一次正在进行")
    }

    // MARK: Ring

    @Test func theRingShowsTwelveSegmentsAtTheRealSize() throws {
        let busy = day((0..<12).map { (8 + Double($0) / 2, 25, false) })
        #expect(try brightSegments(on: busy, now: 21) == 12)
        #expect(try brightSegments(on: day([]), now: 21) == 0)
    }

    /// Counts the bright stretches along the ring of the smallest Lock Screen circle on a 3x display.
    private func brightSegments(on day: ScheduleDay, now: Double) throws -> Int {
        let strip = try #require(FocusDayStrip(day: day, now: hour(now), calendar: Self.calendar))
        let size = 72.0, scale = 3.0
        let view = FocusDayRingView(strip: strip, usesColor: false)
            .frame(width: size, height: size)
            .background(.black)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let bitmap = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(bitmap.data).assumingMemoryBound(to: UInt8.self)
        let radius = size / 2 - 4
        let bright = stride(from: 0.0, through: 270, by: 0.25).map { degrees in
            let angle = (135 + degrees) * .pi / 180
            let column = Int((size / 2 + radius * cos(angle)) * scale)
            let row = Int((size / 2 + radius * sin(angle)) * scale)
            return pixels[row * image.width + column] > 200
        }
        return zip([false] + bright, bright).count { !$0 && $1 }
    }
}
