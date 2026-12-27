import SwiftUI

/// Lands around the reference hour when the page first opens and after each return to today.
/// Other day changes and returns to the page keep the hours on screen.
struct ScheduleTimelineScroll<Timeline: View, Header: View>: View {
    let bounds: DateInterval
    let pointsPerHour: CGFloat
    let reference: Date?
    let nowRequest: Int
    @Binding var saved: ScheduleTimelinePosition?
    let timeline: Timeline
    @ViewBuilder let header: () -> Header

    @State private var viewportHeight: CGFloat = 0
    @State private var shownRequest: Int?
    @State private var position = ScrollPosition()

    var body: some View {
        let landing = viewportHeight > 0 && reference != nil ? nowRequest : nil
        ScrollView { timeline }
        #if os(macOS)
        .scrollEdgeEffectStyle(.hard, for: .top)
        #endif
        .accessibilityIdentifier("schedule-scroll")
        #if DEBUG
        .modifier(ScheduleOffsetRecorder())
        #endif
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            // The scroll container already excludes the pinned bars.
            geometry.containerSize.height
        } action: { _, height in
            viewportHeight = height
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, offset in
            guard let shownRequest else { return }
            saved = ScheduleTimelinePosition(nowRequest: shownRequest, offset: offset)
        }
        #if os(macOS)
        // Keep ticks within the timeline viewport before macOS activates the scroll edge effect.
        .clipped()
        #endif
        .safeAreaBar(edge: .top, spacing: 0, content: header)
        .onAppear {
            guard let saved, saved.nowRequest == nowRequest else { return }
            position.scrollTo(y: saved.offset)
            shownRequest = nowRequest
        }
        .onChange(of: nowRequest) {
            // A tap on the selected tab also makes the system animate the timeline to its top. Landing in the
            // same update as the tap replaces that scroll before it shows a frame.
            land()
        }
        .task(id: landing) {
            guard landing != nil, landing != shownRequest else { return }
            // The first landing waits until the timeline has its size.
            await Task.yield()
            guard !Task.isCancelled else { return }
            land()
        }
    }

    private func land() {
        guard viewportHeight > 0, let reference else { return }
        let firstHour = ScheduleTimelineView.landingHour(
            near: reference, in: bounds, viewportHeight: viewportHeight, pointsPerHour: pointsPerHour
        )
        position.scrollTo(y: CGFloat(firstHour) * pointsPerHour)
        shownRequest = nowRequest
    }
}
