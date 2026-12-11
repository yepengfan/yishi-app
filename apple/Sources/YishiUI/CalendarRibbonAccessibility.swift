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
            Text("Calendar and focus timeline", bundle: .module)
                .accessibilityValue(
                    CalendarRibbonFormatter.readoutText(
                        start: inspection.start,
                        durationSeconds: inspection.window.duration,
                        evaluation: evaluation
                    )
                )
                .accessibilityHint(timelineHint)

            ForEach(freeEvents, id: \.occurrenceID) { event in
                Text("Free event: \(event.title)", bundle: .module)
                    .accessibilityValue(CalendarRibbonFormatter.formatTime(event.startDate))
            }
        }
    }

    private var timelineHint: String {
        String(
            localized: "Swipe horizontally to explore the day. Tap to inspect a time. Double-tap to return to now.",
            bundle: .module
        )
    }
}
