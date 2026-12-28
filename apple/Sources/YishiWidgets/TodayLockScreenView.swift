import SwiftUI
import WidgetKit
import YishiCore

public enum TodayLockScreenLayout: String, CaseIterable, Sendable {
    case rectangular, circular, inline
}

/// The Today widget on the Lock Screen: the count, the total time and the day strip, straight or as a ring.
public struct TodayLockScreenView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.widgetRenderingMode) private var renderingMode
    private let layout: TodayLockScreenLayout
    private let snapshot: TaskWidgetSnapshot
    private let date: Date

    public init(layout: TodayLockScreenLayout, snapshot: TaskWidgetSnapshot, date: Date) {
        self.layout = layout
        self.snapshot = snapshot
        self.date = date
    }

    public var body: some View {
        let day = snapshot.scheduleDay(at: date, calendar: calendar)
        let strip = FocusDayStrip(day: day, now: date, calendar: calendar)
        let text = TodayWidgetText(day: day, locale: locale)
        Group {
            switch layout {
            case .rectangular: rectangular(text, strip: strip)
            case .circular: circular(day, strip: strip)
            case .inline: inline(text)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text.spoken(isInProgress: snapshot.focus(at: date) != nil)))
        .widgetURL(TaskWidgetLink.schedule)
        .containerBackground(.clear, for: .widget)
    }

    private var usesColor: Bool { renderingMode == .fullColor }

    // The system gives these shapes one fixed size at every text size, so their type is fixed too.
    private func rectangular(_ text: TodayWidgetText, strip: FocusDayStrip?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if text.day.focus.isEmpty {
                Text(verbatim: text.noFocus)
                    .font(.system(size: 14, weight: .semibold))
                    .minimumScaleFactor(0.7)
                    .frame(height: 28)
            } else {
                // A narrow widget makes the unit smaller before it touches the number.
                ViewThatFits(in: .horizontal) {
                    ForEach([12, 11, 10, 9], id: \.self) { unit in
                        headline(text, unit: unit)
                    }
                }
                .frame(height: 28)
            }
            if let strip {
                FocusDayStripView(strip: strip, height: 17, usesColor: usesColor)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func headline(_ text: TodayWidgetText, unit: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(text.count(size: 26, unit: .system(size: unit)))
            Spacer(minLength: 5)
            Text(verbatim: text.shortTime)
                .font(.system(size: min(unit, 11)))
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }

    private func circular(_ day: ScheduleDay, strip: FocusDayStrip?) -> some View {
        ZStack {
            if let strip {
                FocusDayRingView(strip: strip, usesColor: usesColor)
            }
            VStack(spacing: 0) {
                Text(day.completedPomodoros, format: .number)
                    .font(.system(size: 27, weight: .semibold))
                    .monospacedDigit()
                    .frame(height: 27)
                Text("focus", bundle: .module)
                    .font(.system(size: 9, weight: .medium))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 12)
        }
    }

    private func inline(_ text: TodayWidgetText) -> some View {
        ViewThatFits(in: .horizontal) {
            ForEach(text.lines, id: \.self) { line in
                Label {
                    Text(verbatim: line)
                } icon: {
                    Image(systemName: "scope")
                }
            }
        }
    }
}
