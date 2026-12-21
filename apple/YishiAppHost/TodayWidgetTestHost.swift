#if DEBUG
import SwiftUI
import WidgetKit
import YishiCore
import YishiWidgets

/// Shows the Today widget inside the app for UI tests, either live or as one page per fixture state.
struct TodayWidgetTestHost: View {
    private enum Appearance: String, CaseIterable {
        case light, dark, tinted, largeText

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

    var body: some View {
        if Self.mode == "live" {
            VStack(spacing: 12) {
                widget(.large, snapshot: engine.taskWidgetSnapshot(), date: engine.currentDate)
                Text(verbatim: engine.activeSession.map { "\($0.taskTitle) \(Int($0.plannedSeconds))" } ?? "Ready")
                    .accessibilityIdentifier("today-widget-timer")
            }
        } else {
            fixturePage
        }
    }

    private var fixturePage: some View {
        let states = TodayWidgetFixture.State.allCases
        let state = states[page / Appearance.allCases.count % states.count]
        let appearance = Appearance.allCases[page % Appearance.allCases.count]
        return VStack(spacing: 8) {
            if let fixture = try? TodayWidgetFixture(state, titles: Self.titles, calendar: .current) {
                sizes(fixture)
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

    private func sizes(_ fixture: TodayWidgetFixture) -> some View {
        #if os(macOS)
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                widget(.small, snapshot: fixture.snapshot, date: fixture.date)
                widget(.medium, snapshot: fixture.snapshot, date: fixture.date)
            }
            widget(.large, snapshot: fixture.snapshot, date: fixture.date)
        }
        #else
        VStack(spacing: 8) {
            ForEach(TodayWidgetLayout.allCases, id: \.self) { widget($0, snapshot: fixture.snapshot, date: fixture.date) }
        }
        #endif
    }

    private func widget(_ layout: TodayWidgetLayout, snapshot: TaskWidgetSnapshot, date: Date) -> some View {
        TodayWidgetView(layout: layout, snapshot: snapshot, date: date)
            .padding(16)
            .frame(width: layout == .small ? 158 : 338, height: layout == .large ? 354 : 158)
            .background(.background, in: .rect(cornerRadius: 22))
    }
}
#endif
