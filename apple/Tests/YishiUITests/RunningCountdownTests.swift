#if os(macOS)
import AppKit
import SwiftUI
import Testing
import YishiCore
@testable import YishiUI

@MainActor
struct RunningCountdownTests {
    @Test
    func countdownKeepsItsSizeWhenItPausesResumesOrPassesAnHour() throws {
        let timer = try RunningTimer(minutes: 60)
        let engine = timer.engine
        #expect(engine.displayTimeText() == "1:00:00")
        let start = size(of: timer.row)

        timer.clock.advance(by: 1)
        #expect(engine.displayTimeText() == "59:59")
        #expect(size(of: timer.row) == start)

        engine.pauseFocus()
        #expect(size(of: timer.row) == start)

        engine.resumeFocus()
        #expect(size(of: timer.row) == start)
    }

    @Test
    func countdownIsAsTallAsThePlayButton() throws {
        let play = size(of: RowPlayButton(label: Text(verbatim: "Play")) {})
        #expect(play.height > 0)
        let timer = try RunningTimer(minutes: 25)
        #expect(size(of: timer.row).height == play.height)
    }

    @Test
    func pausedCountdownFollowsTheAppearanceWhileItIsShown() throws {
        let timer = try RunningTimer(minutes: 25)
        timer.engine.pauseFocus()
        let host = NSHostingView(rootView: CompactTimerCountdown(engine: timer.engine, now: timer.clock.now()).font(.largeTitle))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        for (name, expected) in [(NSAppearance.Name.aqua, 0.75), (.darkAqua, 1), (.aqua, 0.75)] {
            window.appearance = NSAppearance(named: name)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            host.layoutSubtreeIfNeeded()
            #expect(abs(try strongestAlpha(in: host) - expected) < 0.03, "\(name.rawValue)")
        }
    }

    private func strongestAlpha(in view: NSView) throws -> Double {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        var alpha = 0.0
        for x in 0..<bitmap.pixelsWide {
            for y in 0..<bitmap.pixelsHigh { alpha = max(alpha, bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) }
        }
        return Double(alpha)
    }

    /// Computed against the opaque card color only. The digits sit on glass, whose contrast needs a screenshot.
    @Test(arguments: [ColorScheme.light, .dark])
    func pausedAccentKeepsThreeToOneAgainstTheOpaqueCardColor(scheme: ColorScheme) throws {
        let opacity = CompactTimerStyle.countdownOpacity(for: .paused, in: scheme)
        #expect(opacity == (scheme == .dark ? 1 : 0.75))
        #expect(CompactTimerStyle.countdownOpacity(for: .focusing, in: scheme) == 1)

        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let card = components(YishiPalette.cardSurface.resolve(in: environment))
        for accent in [YishiPalette.focus, YishiPalette.overrun] {
            let ink = components(accent.resolve(in: environment))
            let dimmed = zip(ink, card).map { $0 * opacity + $1 * (1 - opacity) }
            #expect(contrast(dimmed, card) >= 3)
        }
    }

    @MainActor
    private struct RunningTimer {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_765_171_200))
        let engine: PomodoroEngine
        let task: TaskItem

        init(minutes: Int) throws {
            engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
            task = try #require(engine.addTask(title: "Report"))
            engine.openTimer(for: .task(task.id))
            engine.selectDuration(minutes: minutes)
            engine.startFocus()
        }

        var row: TimerRowButton {
            TimerRowButton(engine: engine, target: .task(task.id), title: task.title, identifier: "timer") {}
        }
    }

    private func size(of view: some View) -> CGSize {
        NSHostingView(rootView: view.fixedSize()).fittingSize
    }

    private func components(_ color: Color.Resolved) -> [Double] {
        [Double(color.red), Double(color.green), Double(color.blue)]
    }

    private func contrast(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let luminances = [lhs, rhs].map { color in
            zip(color, [0.2126, 0.7152, 0.0722]).map { channel, weight in
                weight * (channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4))
            }.reduce(0, +)
        }.sorted()
        return (luminances[1] + 0.05) / (luminances[0] + 0.05)
    }
}
#endif
