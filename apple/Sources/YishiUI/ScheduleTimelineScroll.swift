import SwiftUI

struct ScheduleTimelineScroll<Timeline: View, Header: View>: View {
    let bounds: DateInterval
    let pointsPerHour: CGFloat
    let reference: Date?
    let timeline: Timeline
    @ViewBuilder let header: () -> Header

    @State private var viewportHeight: CGFloat = 0
    @State private var positionedDay: Date?
    @State private var position = ScrollPosition()

    var body: some View {
        let readyDay = viewportHeight > 0 && reference != nil ? bounds.start : nil
        ScrollView { timeline }
        #if os(macOS)
        .scrollEdgeEffectStyle(.hard, for: .top)
        #endif
        .accessibilityIdentifier("schedule-scroll")
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            // The scroll container already excludes the pinned bars.
            geometry.containerSize.height
        } action: { _, height in
            viewportHeight = height
        }
        #if os(macOS)
        // Keep ticks within the timeline viewport before macOS activates the scroll edge effect.
        .clipped()
        #endif
        .safeAreaBar(edge: .top, spacing: 0, content: header)
        .task(id: readyDay) {
            guard let readyDay, readyDay != positionedDay, let reference else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            let firstHour = ScheduleTimelineView.landingHour(
                near: reference, in: bounds, viewportHeight: viewportHeight, pointsPerHour: pointsPerHour
            )
            position.scrollTo(y: CGFloat(firstHour) * pointsPerHour)
            positionedDay = readyDay
        }
    }
}
