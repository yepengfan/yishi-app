import SwiftUI
import YishiCore

/// Preserves the focus-window announcement and adds separate descriptions for free events.
struct CalendarRibbonAccessibility: View {
    let inspection: RibbonInspection
    let evaluation: LoupeWindowEvaluation
    let ribbonEvents: [CalendarEvent]
    let bounds: ClosedRange<Date>

    var body: some View {
        let freeEvents = ribbonEvents.filter {
            $0.availability == .free && $0.startDate < bounds.upperBound && $0.endDate > bounds.lowerBound
        }

        VStack {
            Text("日历与专注时间轴")
                .accessibilityValue(
                    CalendarRibbonFormatter.readoutText(
                        start: inspection.start,
                        durationSeconds: inspection.window.duration,
                        evaluation: evaluation
                    )
                )
                .accessibilityHint("左右滑动查看全天日程，轻点定位时间，双击回到现在")

            ForEach(freeEvents, id: \.occurrenceID) { event in
                Text("Free event: \(event.title)", bundle: .module)
                    .accessibilityValue(CalendarRibbonFormatter.formatHHmm(event.startDate))
            }
        }
    }
}
