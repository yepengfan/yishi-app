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
        let sentence = Text(verbatim: text.spoken(isInProgress: snapshot.focus(at: date) != nil))
        Group {
            switch layout {
            case .rectangular: rectangular(text, strip: strip).spoken(as: sentence)
            case .circular: circular(day, strip: strip).spoken(as: sentence)
            case .inline: inline(text).accessibilityElement(children: .ignore).accessibilityLabel(sentence)
            }
        }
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
                    ForEach(TodayLockScreenHeadline.Style.widestFirst, id: \.self) { style in
                        TodayLockScreenHeadline(text: text, style: style)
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

struct TodayLockScreenHeadline: View {
    struct Style: Hashable {
        let size: CGFloat
        var width = Font.Width.standard

        // Condensed letters at a readable size are clearer than normal ones at 9 points.
        static let widestFirst = [
            Self(size: 12), Self(size: 11), Self(size: 10), Self(size: 11, width: .condensed), Self(size: 10, width: .condensed)
        ]
    }

    let text: TodayWidgetText
    let style: Style

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(text.count(size: 26, unit: .system(size: style.size).width(style.width)))
            Spacer(minLength: 5)
            Text(verbatim: text.shortTime)
                .font(.system(size: min(style.size, 11)).width(style.width))
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

private extension View {
    /// The Lock Screen puts the label of a drawn view on one of its small shapes. A clear layer gives it the whole widget.
    func spoken(as sentence: Text) -> some View {
        accessibilityHidden(true)
            .overlay {
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel(sentence)
            }
    }
}
