import SwiftUI
import YishiCore

/// Glass effect identifiers shared across the zero-modal Liquid Glass ribbon family.
enum RibbonGlassID: String, Hashable, Sendable {
    case calendarButton
    case returnToNowButton
}

/// Scrollable Liquid Glass timeline with a frameless ghost block and native circular controls.
public struct CalendarFocusRibbonView: View {
    static let ribbonHeight: CGFloat = 46
    static let rulerBandHeight: CGFloat = 15
    static let trackTopY: CGFloat = 17
    static let trackHeight: CGFloat = 23
    static let rowSpacing: CGFloat = 10
    static let buttonSpacing: CGFloat = 5
    static let glassContainerSpacing: CGFloat = 9

    @Namespace private var glassNamespace

    private let now: Date
    private let sessions: [FocusSession]
    private let segments: [FocusRibbonSegment]
    private let busyEvents: [CalendarEvent]
    private let inspection: RibbonInspection
    private let calendarAuthorized: Bool
    private let onOpenCalendarSheet: () -> Void

    @Binding private var inspectStart: Date
    @State private var anchoredLayout: DayTimelineEngine.RibbonScrollLayout?
    @State private var scrollPosition = ScrollPosition(x: 0)
    @State private var scrollPhase: ScrollPhase = .idle
    @State private var programmaticScroll: UUID?
    @State private var showsReturnButton = false
    @State private var lastAppliedNow: Date
    @State private var returnToNowTrigger: Int = 0

#if os(macOS)
    @GestureState private var isPointerDragActive = false
    @State private var visibleScrollOffset: CGFloat = 0
    @State private var pointerDrag: TimelinePointerDrag?
    @State private var isPointerGliding = false
#endif

    public init(
        now: Date,
        sessions: [FocusSession],
        segments: [FocusRibbonSegment],
        busyEvents: [CalendarEvent],
        inspectStart: Binding<Date>,
        inspection: RibbonInspection,
        calendarAuthorized: Bool,
        onOpenCalendarSheet: @escaping () -> Void
    ) {
        self.now = now
        self.sessions = sessions
        self.segments = segments
        self.busyEvents = busyEvents
        self._inspectStart = inspectStart
        self.inspection = inspection
        self.calendarAuthorized = calendarAuthorized
        self.onOpenCalendarSheet = onOpenCalendarSheet

        self._lastAppliedNow = State(initialValue: now)
    }

    private var isPointerScrolling: Bool {
#if os(macOS)
        isPointerDragActive || isPointerGliding
#else
        false
#endif
    }

    private var isManuallyScrolling: Bool {
        scrollPhase == .interacting || scrollPhase == .decelerating || isPointerScrolling
    }

    private var isRibbonSettled: Bool {
        scrollPhase == .idle && !isPointerScrolling && programmaticScroll == nil
    }

    private var dayBounds: ClosedRange<Date> {
        DayTimelineEngine.dayBounds(
            for: now,
            events: busyEvents,
            sessions: sessions
        )
    }

    private var evaluation: LoupeWindowEvaluation {
        DayTimelineEngine.evaluateWindow(
            start: inspection.start,
            durationSeconds: inspection.window.duration,
            now: now,
            busyEvents: busyEvents,
            sessions: sessions
        )
    }

    private var allDaySegments: [FocusRibbonSegment] {
        let dayDuration = max(3600, now.timeIntervalSince(dayBounds.lowerBound))
        let recorded = RollingFocusWindow.segments(
            from: sessions,
            activeSession: nil,
            endingAt: now,
            duration: dayDuration
        )
        let activeOnly = segments.filter(\.isLive)
        let recordedIDs = Set(recorded.map(\.id))
        return recorded + activeOnly.filter { !recordedIDs.contains($0.id) }
    }

    public var body: some View {
        GeometryReader { row in
            // The button changes the visible span, so its animation never changes the scroll offset.
            let projectionWidth = row.size.width - Self.rowSpacing - Self.ribbonHeight
            HStack(spacing: Self.rowSpacing) {
                scrollableTimelineCapsule(projectionWidth: projectionWidth)
                GlassEffectContainer(spacing: Self.glassContainerSpacing) {
                    HStack(spacing: Self.buttonSpacing) {
                        if showsReturnButton {
                            returnToNowButton
                        }
                        calendarFilterButton
                    }
                }
            }
        }
        .frame(height: Self.ribbonHeight)
        .onChange(of: desiredReturnVisibility, initial: true) { _, visible in
            withAnimation(.smooth(duration: 0.42)) {
                showsReturnButton = visible
            }
        }
    }

    private var desiredReturnVisibility: Bool {
        DayTimelineEngine.returnButtonVisibility(
            wasVisible: showsReturnButton,
            isAway: inspection.showsReturnToNow,
            isSettled: isRibbonSettled
        )
    }

    private func scrollableTimelineCapsule(projectionWidth: CGFloat) -> some View {
        GeometryReader { proxy in
            let layout = DayTimelineEngine.RibbonScrollLayout(
                viewportWidth: proxy.size.width,
                bounds: dayBounds,
                projectionWidth: projectionWidth
            )

            ScrollView(.horizontal, showsIndicators: false) {
                timelineContent(layout: layout)
            }
            .scrollEdgeEffectStyle(.soft, for: .horizontal)
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { old, new in
                // Ignore offsets from relayout, even when scrolling is still in progress.
                guard anchoredLayout == layout, old.containerSize.width == new.containerSize.width,
                      old.contentSize.width == new.contentSize.width else { return }
                let offset = new.contentOffset.x + new.contentInsets.leading
                let updated = layout.date(atOffset: offset)
#if os(macOS)
                visibleScrollOffset = layout.offset(for: updated)
#endif
                guard isManuallyScrolling, scrollPosition.isPositionedByUser || isPointerScrolling else { return }
                if abs(updated.timeIntervalSince(inspectStart)) >= 1 {
                    inspectStart = updated
                }
            }
            .onScrollPhaseChange { oldPhase, newPhase in
                scrollPhase = newPhase
                if newPhase == .tracking || newPhase == .interacting {
                    programmaticScroll = nil
                }
#if os(macOS)
                // The scroll view can keep animating after SwiftUI's animation completion runs.
                if oldPhase == .animating, newPhase != .animating { isPointerGliding = false }
#endif
            }
            .task(id: layout) {
                await Task.yield()
                guard !Task.isCancelled else { return }
                reanchorIfNeeded(layout)
            }
            .onChange(of: layout) { _, updated in
                reanchorIfNeeded(updated)
            }
            .onChange(of: isRibbonSettled) { _, settled in
                if settled { reanchorIfNeeded(layout) }
            }
            .onChange(of: now) { _, updatedNow in
                guard isRibbonSettled, anchoredLayout == layout,
                      DayTimelineEngine.isAnchoredNearNow(inspectStart: inspectStart, now: lastAppliedNow) else {
                    lastAppliedNow = updatedNow
                    return
                }
                lastAppliedNow = updatedNow
                scrollToDate(updatedNow, layout: layout, animated: false)
            }
            .onChange(of: returnToNowTrigger) { _, _ in
                scrollToDate(now, layout: layout, animated: true)
            }
            .clipShape(Capsule())
        }
        .frame(height: Self.ribbonHeight)
        .glassEffect(.regular.interactive(), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Calendar and focus timeline", bundle: .module))
        .accessibilityValue(
            CalendarRibbonFormatter.readoutText(
                start: inspection.start,
                durationSeconds: inspection.window.duration,
                evaluation: evaluation
            )
        )
        .accessibilityHint(timelineAccessibilityHint)
    }

    private var timelineAccessibilityHint: String {
        String(
            localized: "Swipe horizontally to explore the day. Tap to inspect a time. Double-tap to return to now.",
            bundle: .module
        )
    }

    @ViewBuilder
    private func timelineContent(layout: DayTimelineEngine.RibbonScrollLayout) -> some View {
        let track = CalendarRibbonTrack(
            now: now,
            dayBounds: dayBounds,
            segments: allDaySegments,
            busyEvents: busyEvents,
            inspection: inspection,
            evaluation: evaluation,
            pointsPerSecond: layout.pointsPerSecond,
            leadingPad: layout.anchorX,
            totalWidth: layout.viewportWidth + layout.offset(for: dayBounds.upperBound)
        )
        .contentShape(Rectangle())

#if os(macOS)
        track
            .gesture(
                pointerPan(layout: layout).exclusively(
                    before: TapGesture(count: 2)
                        .onEnded { scrollToDate(now, layout: layout, animated: true) }
                        .exclusively(before: SpatialTapGesture().onEnded {
                            selectTimestamp(at: $0.location.x, layout: layout)
                        })
                )
            )
            .onChange(of: isPointerDragActive) { _, active in
                if !active { pointerDrag = nil }
            }
#else
        track
            .onTapGesture(count: 2) {
                scrollToDate(now, layout: layout, animated: true)
            }
            .onTapGesture(count: 1) { location in
                selectTimestamp(at: location.x, layout: layout)
            }
#endif
    }

    private func selectTimestamp(at x: CGFloat, layout: DayTimelineEngine.RibbonScrollLayout) {
        scrollToDate(layout.date(atOffset: x - layout.anchorX), layout: layout, animated: true)
    }

    private func reanchorIfNeeded(_ layout: DayTimelineEngine.RibbonScrollLayout) {
        guard isRibbonSettled, anchoredLayout != layout else { return }
        let previous = anchoredLayout
        anchoredLayout = layout
        guard previous?.bounds != layout.bounds || previous?.pointsPerSecond != layout.pointsPerSecond else { return }
        scrollToDate(inspection.start, layout: layout, animated: false)
        lastAppliedNow = now
    }

#if os(macOS)
    private func pointerPan(layout: DayTimelineEngine.RibbonScrollLayout) -> some Gesture {
        // The timeline moves under the pointer, so sample translation in a stationary space.
        DragGesture(minimumDistance: TimelinePointerDrag.minimumDistance, coordinateSpace: .global)
            .updating($isPointerDragActive) { value, active, _ in
                active = active || TimelinePointerDrag.reachesThreshold(
                    horizontal: value.translation.width,
                    vertical: value.translation.height
                )
            }
            .onChanged { value in
                guard anchoredLayout == layout else { return }
                var drag = pointerDrag ?? TimelinePointerDrag(
                    initialOffset: visibleScrollOffset,
                    maximumOffset: layout.offset(for: layout.bounds.upperBound)
                )
                let offset = drag.move(to: value.translation.width)
                pointerDrag = drag
                isPointerGliding = false
                scrollPosition.scrollTo(x: offset)
            }
            .onEnded { value in
                guard anchoredLayout == layout, var drag = pointerDrag else { return }
                _ = drag.move(to: value.translation.width)
                let target = drag.glideTarget(predictedTranslation: value.predictedEndTranslation.width)

                guard abs(target - visibleScrollOffset) >= 1 else {
                    scrollToDate(layout.date(atOffset: target), layout: layout, animated: false)
                    return
                }
                isPointerGliding = true
                withAnimation(.easeOut(duration: 0.28), completionCriteria: .removed) {
                    scrollPosition.scrollTo(x: target)
                } completion: {
                    if isPointerGliding && scrollPhase != .animating {
                        isPointerGliding = false
                    }
                }
            }
    }
#endif

    private var calendarFilterButton: some View {
        glassButton(
            symbol: "calendar",
            tint: calendarAuthorized ? .primary : .secondary,
            id: .calendarButton,
            action: onOpenCalendarSheet
        )
        .accessibilityLabel(String(localized: "Calendar Sources and Filters", bundle: .module))
    }

    private var returnToNowButton: some View {
        glassButton(symbol: "clock.arrow.circlepath", tint: .primary, id: .returnToNowButton, action: scrollBackToNow)
            .help(String(localized: "Return to Now", bundle: .module))
            .accessibilityLabel(String(localized: "Return to Now", bundle: .module))
            .keyboardShortcut("t", modifiers: .command)
    }

    private func glassButton(symbol: String, tint: Color, id: RibbonGlassID, action: @escaping () -> Void) -> some View {
        // Account for each platform's glass button insets so the actual surfaces can morph.
        #if os(macOS)
        let labelSize: CGFloat = 36
        #else
        let labelSize: CGFloat = 32
        #endif
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: labelSize, height: labelSize)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(nil as Color?)
        .glassEffectID(id, in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)
        .frame(width: Self.ribbonHeight, height: Self.ribbonHeight)
    }

    private func scrollBackToNow() {
        returnToNowTrigger += 1
    }

    private func scrollToDate(
        _ targetDate: Date,
        layout: DayTimelineEngine.RibbonScrollLayout,
        animated: Bool
    ) {
        let targetX = layout.offset(for: targetDate)
        inspectStart = layout.date(atOffset: targetX)
#if os(macOS)
        isPointerGliding = false
        if !animated { visibleScrollOffset = targetX }
#endif
        if animated {
            let request = UUID()
            programmaticScroll = request
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86), completionCriteria: .removed) {
                scrollPosition.scrollTo(x: targetX)
            } completion: {
                if programmaticScroll == request { programmaticScroll = nil }
            }
        } else {
            scrollPosition.scrollTo(x: targetX)
        }
    }
}

private struct CalendarRibbonTrack: View {
    let now: Date
    let dayBounds: ClosedRange<Date>
    let segments: [FocusRibbonSegment]
    let busyEvents: [CalendarEvent]
    let inspection: RibbonInspection
    let evaluation: LoupeWindowEvaluation
    let pointsPerSecond: CGFloat
    let leadingPad: CGFloat
    let totalWidth: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: totalWidth, height: CalendarFocusRibbonView.ribbonHeight)

            hourTickLayer
            nowMarkerLayer
            busyEventBackgroundLayer
            sessionLayer
            framelessGhostBlockLayer
            busyEventTitleLayer
        }
        .frame(width: totalWidth, height: CalendarFocusRibbonView.ribbonHeight, alignment: .topLeading)
    }

    @ViewBuilder
    private var hourTickLayer: some View {
        let hourTicks = CalendarRibbonFormatter.hourTicks(in: dayBounds)
        ForEach(hourTicks, id: \.self) { hourDate in
            let xPos = leadingPad + xOffset(for: hourDate)
            Rectangle()
                .fill(Color.secondary.opacity(0.12))
                .frame(width: 0.75, height: CalendarFocusRibbonView.ribbonHeight - 10)
                .offset(x: xPos, y: 5)

            Text(CalendarRibbonFormatter.formatTime(hourDate))
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
                .offset(x: xPos + 4, y: 3)
        }
    }

    @ViewBuilder
    private var busyEventBackgroundLayer: some View {
        ForEach(busyEvents, id: \.occurrenceID) { event in
            if let span = clampedTrackSpan(start: event.startDate, end: event.endDate), span.width >= 3 {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(YishiPalette.calendarBusyFill)
                    DiagonalHatchShape(spacing: 6)
                        .stroke(YishiPalette.calendarBusyHatch, lineWidth: 0.9)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(YishiPalette.calendarBusyStroke, lineWidth: 0.85)
                }
                .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight)
                .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)
            }
        }
    }

    @ViewBuilder
    private var busyEventTitleLayer: some View {
        ForEach(busyEvents, id: \.occurrenceID) { event in
            if let span = clampedTrackSpan(start: event.startDate, end: event.endDate), span.width >= 34 {
                Text(event.title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(YishiPalette.calendarBusyInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 4)
                    .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight, alignment: .leading)
                    .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var sessionLayer: some View {
        ForEach(segments) { segment in
            if let span = clampedTrackSpan(start: segment.originalStart, end: segment.originalEnd), span.width >= 2 {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(segmentColor(for: segment.kind))
                    .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight)
                    .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)
            }
        }
    }

    @ViewBuilder
    private var framelessGhostBlockLayer: some View {
        if let span = clampedTrackSpan(start: inspection.start, end: inspection.window.end), span.width >= 3 {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(ghostFillColor)
                .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight)
                .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)

            ForEach(inspection.overlapSlices, id: \.self) { slice in
                if let overlap = clampedTrackSpan(start: slice.start, end: slice.end), overlap.width >= 1.5 {
                    DiagonalHatchShape(spacing: 5.5)
                        .stroke(YishiPalette.conflictOverlapHatch, lineWidth: 0.9)
                        .frame(width: overlap.width, height: CalendarFocusRibbonView.trackHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .offset(x: overlap.minX, y: CalendarFocusRibbonView.trackTopY)
                }
            }
        }
    }

    private var nowMarkerLayer: some View {
        let nowX = leadingPad + xOffset(for: now)
        return ZStack(alignment: .top) {
            if inspection.showsReturnToNow {
                Rectangle()
                    .fill(YishiPalette.focus.opacity(0.25))
                    .frame(width: 1, height: CalendarFocusRibbonView.ribbonHeight)
            }
            Circle()
                .fill(YishiPalette.focus)
                .frame(width: 4.5, height: 4.5)
                .offset(y: 4)
        }
        .offset(x: nowX - 2.25)
        .allowsHitTesting(false)
    }

    private var ghostFillColor: Color {
        if case .past = evaluation {
            return YishiPalette.caliperNeutralFill
        }
        return inspection.infoLine.isConflict ? YishiPalette.ghostConflictFill : YishiPalette.ghostFreeFill
    }

    private func xOffset(for date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(dayBounds.lowerBound)) * pointsPerSecond
    }

    private func clampedTrackSpan(start: Date, end: Date) -> (minX: CGFloat, width: CGFloat)? {
        let clampedStart = max(start, dayBounds.lowerBound)
        let clampedEnd = min(end, dayBounds.upperBound)
        guard clampedEnd > clampedStart else { return nil }
        let minX = leadingPad + xOffset(for: clampedStart)
        let width = CGFloat(clampedEnd.timeIntervalSince(clampedStart)) * pointsPerSecond
        return (minX, width)
    }

    private func segmentColor(for kind: FocusRibbonSegment.Kind) -> Color {
        switch kind {
        case .completed, .active:
            return YishiPalette.focus
        case .interrupted:
            return Color.secondary.opacity(0.28)
        }
    }
}
