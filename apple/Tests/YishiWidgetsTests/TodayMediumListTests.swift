import AppKit
import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiWidgets

@MainActor
@Suite("Task list of the medium Today widget")
struct TodayMediumListTests {
    /// The space that the margins leave on the smallest iPhone and on iPad mini.
    private nonisolated static let sizes = [CGSize(width: 306, height: 126), CGSize(width: 273, height: 109)]
    private let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_152_000 + 10 * 3_600))
    private let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func engine(tasks count: Int) -> PomodoroEngine {
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), settings: FocusSettings())
        for index in 0..<count {
            engine.addTask(title: "Training \(index)", deadline: clock.now().addingTimeInterval(3_600), calendar: calendar)
        }
        return engine
    }

    @Test(arguments: 1...3, sizes)
    func theFirstTitleIsLevelWithToday(count: Int, size: CGSize) throws {
        let ink = try ink(engine(tasks: count), size: size)
        // Both begin with the same capital letter.
        #expect(abs(ink.title.lowerBound - ink.summary.lowerBound) <= 1)
    }

    @Test(arguments: sizes)
    func theCheckedLastTaskStaysAtTheTopUntilAllDone(size: CGSize) throws {
        let engine = engine(tasks: 1)
        engine.completeWidgetTask(try #require(engine.tasks.first).id, calendar: calendar)
        let checked = try ink(engine, size: size)
        #expect(abs(checked.title.lowerBound - checked.summary.lowerBound) <= 1)
        let allDone = try ink(engine, size: size, after: TaskWidgetLeaving.visibleInterval).title
        #expect(abs((allDone.lowerBound + allDone.upperBound) / 2 - size.height / 2) <= 4)
    }

    @Test(arguments: sizes)
    func aDayWithoutTasksSaysSoInTheMiddle(size: CGSize) throws {
        let text = try ink(engine(tasks: 0), size: size).title
        #expect(abs((text.lowerBound + text.upperBound) / 2 - size.height / 2) <= 2)
    }

    /// The first and last line with ink, in points, of the summary on the left and of the titles on the right.
    private func ink(
        _ engine: PomodoroEngine, size: CGSize, after seconds: Double = 0
    ) throws -> (summary: ClosedRange<Double>, title: ClosedRange<Double>) {
        let scale = 2.0
        let view = TodayWidgetView(
            layout: .medium, snapshot: engine.taskWidgetSnapshot(calendar: calendar),
            date: clock.now().addingTimeInterval(seconds)
        )
        let renderer = ImageRenderer(content: view
            .frame(width: size.width, height: size.height)
            .background(.white)
            .environment(\.colorScheme, .light)
            .environment(\.calendar, calendar)
            .environment(\.locale, Locale(identifier: "en_US")))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let bitmap = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = try #require(bitmap.data).assumingMemoryBound(to: UInt8.self)
        func rows(from left: Double, to right: Double) throws -> ClosedRange<Double> {
            let lines = (0..<image.height).filter { line in
                (Int(left * scale)..<Int(right * scale)).contains { pixels[line * image.width + $0] < 190 }
            }
            return Double(try #require(lines.first)) / scale...Double(try #require(lines.last)) / scale
        }
        // The circle stands between the divider and the titles.
        let titles = size.width * 0.44 + 14 * 2 + 1 + 30
        return (try rows(from: 0, to: size.width * 0.44), try rows(from: titles, to: size.width))
    }
}
