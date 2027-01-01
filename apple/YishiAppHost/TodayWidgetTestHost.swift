#if DEBUG
import SwiftUI
import WidgetKit
import YishiCore
import YishiWidgets

/// Shows the Today widget inside the app for UI tests: live, as one page per fixture state, or as its Lock Screen shapes.
struct TodayWidgetTestHost: View {
    private enum Appearance: String, CaseIterable {
        case light, dark, tinted, largeText, padMini

        var scheme: ColorScheme { self == .dark || self == .tinted ? .dark : .light }
        var mode: WidgetRenderingMode { self == .tinted ? .accented : .fullColor }
    }

    private static var mode: String? { ProcessInfo.processInfo.environment["YISHI_TODAY_WIDGET"] }
    static var isEnabled: Bool { TaskWidgetTestHost.isEnabled && mode != nil }

    private static var titles: TodayWidgetFixture.Titles {
        ProcessInfo.processInfo.environment["YISHI_TODAY_WIDGET_TITLES"].flatMap {
            try? JSONDecoder().decode(TodayWidgetFixture.Titles.self, from: Data($0.utf8))
        } ?? .english
    }

    let engine: PomodoroEngine
    @State private var page = 0
    @State private var isLater = false

    var body: some View {
        if Self.mode == "live" {
            VStack(spacing: 12) {
                // The test turns to the next entry of the timeline itself, so a slow run cannot miss the check mark.
                widget(
                    .large, snapshot: engine.taskWidgetSnapshot(),
                    date: engine.currentDate.addingTimeInterval(isLater ? 5 : 0)
                )
                Button("Later") { isLater = true }
                    .accessibilityIdentifier("today-widget-later")
                Text(verbatim: engine.activeSession.map { "\($0.taskTitle) \(Int($0.plannedSeconds))" } ?? "Ready")
                    .accessibilityIdentifier("today-widget-timer")
            }
        } else if Self.mode == "lock-screen" {
            #if os(iOS)
            lockScreenPage
            #endif
        } else {
            fixturePage
        }
    }

    #if os(iOS)
    /// All four days of the approved prototype on one page, on a dark or a light background.
    private var lockScreenPage: some View {
        let isDark = page.isMultiple(of: 2)
        // The largest and the smallest space that an iPhone leaves inside the shapes.
        let size = isDark ? CGSize(width: 158, height: 60) : CGSize(width: 141, height: 56)
        return VStack(spacing: 8) {
            VStack(spacing: 14) {
                ForEach(TodayWidgetFixture.LockScreenState.allCases, id: \.self) { state in
                    if let fixture = try? TodayWidgetFixture(state, calendar: .current) {
                        VStack(spacing: 6) {
                            lockScreenShape(.inline, fixture)
                                .font(.system(size: 17, weight: .semibold))
                                .frame(width: size.width + 90, height: 26)
                            HStack(spacing: 12) {
                                lockScreenShape(.rectangular, fixture).frame(width: size.width, height: size.height)
                                lockScreenShape(.circular, fixture).frame(width: size.height, height: size.height)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(isDark ? .black : .white)
            .environment(\.colorScheme, isDark ? .dark : .light)
            .environment(\.widgetRenderingMode, .vibrant)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today-lock-screen-\(isDark ? "dark" : "light")")
            Button("Next image") { page += 1 }
                .accessibilityIdentifier("today-widget-next-page")
        }
    }

    private func lockScreenShape(_ layout: TodayLockScreenLayout, _ fixture: TodayWidgetFixture) -> some View {
        TodayLockScreenView(layout: layout, snapshot: fixture.snapshot, date: fixture.date)
    }
    #endif

    private var fixturePage: some View {
        let states = TodayWidgetFixture.State.allCases
        let state = states[page / Appearance.allCases.count % states.count]
        let appearance = Appearance.allCases[page % Appearance.allCases.count]
        return VStack(spacing: 8) {
            if let fixture = try? TodayWidgetFixture(state, titles: Self.titles, calendar: .current) {
                sizes(fixture, isPadMini: appearance == .padMini)
                    .padding(8)
                    .background(.gray)
                    .environment(\.colorScheme, appearance.scheme)
                    .environment(\.widgetRenderingMode, appearance.mode)
                    .dynamicTypeSize(appearance == .largeText ? .accessibility5 : .large)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(state.rawValue)-\(appearance.rawValue)"))
                    .accessibilityIdentifier("today-widget-page")
            }
            Button("Next image") { page += 1 }
                .accessibilityIdentifier("today-widget-next-page")
        }
    }

    private func sizes(_ fixture: TodayWidgetFixture, isPadMini: Bool) -> some View {
        #if os(macOS)
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                widget(.small, snapshot: fixture.snapshot, date: fixture.date, isPadMini: isPadMini)
                widget(.medium, snapshot: fixture.snapshot, date: fixture.date, isPadMini: isPadMini)
            }
            widget(.large, snapshot: fixture.snapshot, date: fixture.date, isPadMini: isPadMini)
        }
        #else
        VStack(spacing: 8) {
            ForEach(TodayWidgetLayout.allCases, id: \.self) {
                widget($0, snapshot: fixture.snapshot, date: fixture.date, isPadMini: isPadMini)
            }
        }
        #endif
    }

    private func widget(
        _ layout: TodayWidgetLayout, snapshot: TaskWidgetSnapshot, date: Date, isPadMini: Bool = false
    ) -> some View {
        // iPad mini has the smallest canvas, and its large widget is square.
        let short: CGFloat = isPadMini ? 141 : 158
        let wide: CGFloat = isPadMini ? 305 : 338
        let tall: CGFloat = isPadMini ? 305 : 354
        return TodayWidgetView(layout: layout, snapshot: snapshot, date: date)
            .padding(16)
            .frame(width: layout == .small ? short : wide, height: layout == .large ? tall : short)
            .background(.background, in: .rect(cornerRadius: 22))
    }
}
#endif
