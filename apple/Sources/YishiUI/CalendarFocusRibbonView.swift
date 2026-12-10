import SwiftUI
import YishiCore

/// Glass effect identifiers shared across the zero-modal Liquid Glass ribbon family.
enum RibbonGlassID: String, Hashable, Sendable {
    case timelineBar
    case calendarButton
    case readoutCapsule
}

/// Zero-modal, always-scrollable native Liquid Glass timeline ribbon with Frameless Ghost Block (Option A).
/// - Top row: single persistent directly scrollable Liquid Glass `Capsule` (`height: 46pt`,
///   `~4.4h` viewport across `06:00 - 24:00`) using native `.scrollEdgeEffectStyle(.soft, for: .horizontal)`,
///   paired with a circular Liquid Glass `calendar` button inside one `GlassEffectContainer(spacing: 6)`.
/// - Unified borderless track grammar: solid muted terracotta completed Pomodoros (left of `Now`),
///   subtle diagonal-hatched Cool Slate Blue busy events with crisp non-overlapping short titles,
///   and a borderless translucent ghost Pomodoro block with terracotta diagonal hatching strictly on
///   exact overlap slice(s).
/// - Floating pure `Capsule()` readout pill (`8pt` below): hidden when resting at `Now` with no collision;
///   appears automatically when scrolled away from `Now` OR colliding, with compact `回 Now` action.
public struct CalendarFocusRibbonView: View {
    static let ribbonHeight: CGFloat = 46
    static let rulerBandHeight: CGFloat = 15
    static let trackTopY: CGFloat = 17
    static let trackHeight: CGFloat = 23
    static let rowSpacing: CGFloat = 10
    static let readoutGap: CGFloat = 8
    static let glassContainerSpacing: CGFloat = 6

    @Namespace private var glassNamespace

    private let now: Date
    private let sessions: [FocusSession]
    private let segments: [FocusRibbonSegment]
    private let busyEvents: [CalendarEvent]
    private let plannedDurationSeconds: TimeInterval
    private let calendarAuthorized: Bool
    private let onOpenCalendarSheet: () -> Void
    private let initialDemoInspectOffsetMinutes: Double?

    @State private var inspectStart: Date
    @State private var scrollPosition = ScrollPosition(x: 0)
    @State private var hasSyncedInitialScroll = false
    @State private var isUserScrolling = false
    @State private var lastAppliedNow: Date
    @State private var returnToNowTrigger: Int = 0

#if os(macOS)
    @GestureState private var isPointerDragActive = false
    @State private var visibleScrollOffset: CGFloat = 0
    @State private var pointerDrag: TimelinePointerDrag?
    @State private var pointerGlideID: UUID?
#endif

    public init(
        now: Date,
        sessions: [FocusSession],
        segments: [FocusRibbonSegment],
        busyEvents: [CalendarEvent],
        plannedDurationSeconds: TimeInterval,
        calendarAuthorized: Bool,
        onOpenCalendarSheet: @escaping () -> Void,
        initialDemoInspectOffsetMinutes: Double? = nil
    ) {
        self.now = now
        self.sessions = sessions
        self.segments = segments
        self.busyEvents = busyEvents
        self.plannedDurationSeconds = plannedDurationSeconds
        self.calendarAuthorized = calendarAuthorized
        self.onOpenCalendarSheet = onOpenCalendarSheet
        self.initialDemoInspectOffsetMinutes = initialDemoInspectOffsetMinutes

        let initialTarget = initialDemoInspectOffsetMinutes.map { now.addingTimeInterval($0 * 60) } ?? now
        self._inspectStart = State(initialValue: initialTarget)
        self._lastAppliedNow = State(initialValue: now)
    }

    private var isManuallyScrolling: Bool {
#if os(macOS)
        isUserScrolling || isPointerDragActive || pointerGlideID != nil
#else
        isUserScrolling
#endif
    }

    private var dayBounds: ClosedRange<Date> {
        DayTimelineEngine.dayBounds(
            for: now,
            events: busyEvents,
            sessions: sessions
        )
    }

    private var totalDaySeconds: TimeInterval {
        max(3600, dayBounds.upperBound.timeIntervalSince(dayBounds.lowerBound))
    }

    private var isNearNow: Bool {
        DayTimelineEngine.isAnchoredNearNow(inspectStart: inspectStart, now: now)
    }

    private var activeInspectStart: Date {
        isNearNow ? now : inspectStart
    }

    private var evaluation: LoupeWindowEvaluation {
        DayTimelineEngine.evaluateWindow(
            start: activeInspectStart,
            durationSeconds: plannedDurationSeconds,
            now: now,
            busyEvents: busyEvents,
            sessions: sessions
        )
    }

    private var conflictOverlapSlices: [DateInterval] {
        DayTimelineEngine.conflictOverlapIntervals(
            for: activeInspectStart,
            durationSeconds: plannedDurationSeconds,
            busyEvents: busyEvents
        )
    }

    private var shouldShowReadout: Bool {
        DayTimelineEngine.shouldShowFloatingReadout(
            inspectStart: inspectStart,
            now: now,
            evaluation: evaluation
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
        GlassEffectContainer(spacing: Self.glassContainerSpacing) {
            VStack(spacing: Self.readoutGap) {
                HStack(alignment: .center, spacing: Self.rowSpacing) {
                    scrollableTimelineCapsule
                    calendarFilterButton
                }

                if shouldShowReadout {
                    CalendarRibbonReadoutCapsule(
                        inspectStart: activeInspectStart,
                        durationSeconds: plannedDurationSeconds,
                        evaluation: evaluation,
                        isNearNow: isNearNow,
                        glassNamespace: glassNamespace,
                        glassID: .readoutCapsule,
                        onReturnToNow: scrollBackToNow
                    )
                }
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: shouldShowReadout)
    }

    private var scrollableTimelineCapsule: some View {
        GeometryReader { proxy in
            let viewportWidth = max(160, proxy.size.width)
            let pointsPerSecond = viewportWidth / (DayTimelineEngine.ribbonVisibleHours * 3600.0)
            let anchorX = viewportWidth * DayTimelineEngine.ribbonAnchorRatio
            let timelineWidth = CGFloat(totalDaySeconds) * pointsPerSecond
            let trailingPad = max(0, viewportWidth - anchorX)

            ScrollView(.horizontal, showsIndicators: false) {
                timelineContent(
                    pointsPerSecond: pointsPerSecond,
                    anchorX: anchorX,
                    timelineWidth: timelineWidth,
                    totalWidth: anchorX + timelineWidth + trailingPad
                )
            }
            .scrollEdgeEffectStyle(.soft, for: .horizontal)
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.x + geometry.contentInsets.leading
            } action: { _, newOffsetX in
                guard hasSyncedInitialScroll else { return }
                let clampedX = min(max(0, newOffsetX), timelineWidth)
#if os(macOS)
                visibleScrollOffset = clampedX
#endif
                let seconds = Double(clampedX) / pointsPerSecond
                let updated = dayBounds.lowerBound.addingTimeInterval(seconds)
                if abs(updated.timeIntervalSince(inspectStart)) >= 1 {
                    inspectStart = updated
                }
            }
            .onScrollPhaseChange { _, newPhase in
                isUserScrolling = (newPhase == .interacting || newPhase == .decelerating)
            }
            .onAppear {
                let target = initialDemoInspectOffsetMinutes.map { now.addingTimeInterval($0 * 60) } ?? now
                scrollToDate(target, pointsPerSecond: pointsPerSecond, animated: false)
                lastAppliedNow = now
            }
            .onChange(of: now) { _, updatedNow in
                guard !isManuallyScrolling,
                      DayTimelineEngine.isAnchoredNearNow(inspectStart: inspectStart, now: lastAppliedNow) else {
                    lastAppliedNow = updatedNow
                    return
                }
                lastAppliedNow = updatedNow
                scrollToDate(updatedNow, pointsPerSecond: pointsPerSecond, animated: false)
            }
            .onChange(of: returnToNowTrigger) { _, _ in
                scrollToDate(now, pointsPerSecond: pointsPerSecond, animated: true)
            }
            .clipShape(Capsule())
        }
        .frame(height: Self.ribbonHeight)
        .glassEffect(.regular.interactive(), in: Capsule())
        .glassEffectID(RibbonGlassID.timelineBar, in: glassNamespace)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("日历与专注时间轴")
        .accessibilityValue(
            CalendarRibbonFormatter.readoutText(
                start: activeInspectStart,
                durationSeconds: plannedDurationSeconds,
                evaluation: evaluation
            )
        )
        .accessibilityHint("左右滑动查看全天日程，轻点定位时间，双击回到现在")
    }

    @ViewBuilder
    private func timelineContent(
        pointsPerSecond: CGFloat,
        anchorX: CGFloat,
        timelineWidth: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        let track = CalendarRibbonTrackCanvas(
            now: now,
            dayBounds: dayBounds,
            segments: allDaySegments,
            busyEvents: busyEvents,
            conflictOverlapSlices: conflictOverlapSlices,
            activeInspectStart: activeInspectStart,
            plannedDurationSeconds: plannedDurationSeconds,
            evaluation: evaluation,
            isNearNow: isNearNow,
            pointsPerSecond: pointsPerSecond,
            leadingPad: anchorX,
            totalWidth: totalWidth
        )
        .contentShape(Rectangle())

#if os(macOS)
        track
            .gesture(
                pointerPan(maximumOffset: timelineWidth).exclusively(
                    before: TapGesture(count: 2)
                        .onEnded { scrollToDate(now, pointsPerSecond: pointsPerSecond, animated: true) }
                        .exclusively(before: SpatialTapGesture().onEnded {
                            selectTimestamp(at: $0.location.x, anchorX: anchorX, pointsPerSecond: pointsPerSecond)
                        })
                )
            )
            .onChange(of: isPointerDragActive) { _, active in
                if !active { pointerDrag = nil }
            }
#else
        track
            .onTapGesture(count: 2) {
                scrollToDate(now, pointsPerSecond: pointsPerSecond, animated: true)
            }
            .onTapGesture(count: 1) { location in
                selectTimestamp(at: location.x, anchorX: anchorX, pointsPerSecond: pointsPerSecond)
            }
#endif
    }

    private func selectTimestamp(at x: CGFloat, anchorX: CGFloat, pointsPerSecond: CGFloat) {
        let tappedSeconds = Double(x - anchorX) / pointsPerSecond
        let targetDate = dayBounds.lowerBound.addingTimeInterval(tappedSeconds)
        scrollToDate(targetDate, pointsPerSecond: pointsPerSecond, animated: true)
    }

#if os(macOS)
    private func pointerPan(maximumOffset: CGFloat) -> some Gesture {
        // The timeline moves under the pointer, so sample translation in a stationary space.
        DragGesture(minimumDistance: TimelinePointerDrag.minimumDistance, coordinateSpace: .global)
            .updating($isPointerDragActive) { value, active, _ in
                active = active || TimelinePointerDrag.reachesThreshold(
                    horizontal: value.translation.width,
                    vertical: value.translation.height
                )
            }
            .onChanged { value in
                var drag = pointerDrag ?? TimelinePointerDrag(
                    initialOffset: visibleScrollOffset,
                    maximumOffset: maximumOffset
                )
                let offset = drag.move(to: value.translation.width)
                pointerDrag = drag
                pointerGlideID = nil
                scrollPosition.scrollTo(x: offset)
            }
            .onEnded { value in
                guard var drag = pointerDrag else { return }
                _ = drag.move(to: value.translation.width)
                let target = drag.glideTarget(predictedTranslation: value.predictedEndTranslation.width)

                let glideID = UUID()
                pointerGlideID = glideID
                withAnimation(.easeOut(duration: 0.28)) {
                    scrollPosition.scrollTo(x: target)
                } completion: {
                    if pointerGlideID == glideID { pointerGlideID = nil }
                }
            }
    }
#endif

    private var calendarFilterButton: some View {
        Button(action: onOpenCalendarSheet) {
            Image(systemName: "calendar")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(calendarAuthorized ? .primary : .secondary)
                .frame(width: Self.ribbonHeight, height: Self.ribbonHeight)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .glassEffectID(RibbonGlassID.calendarButton, in: glassNamespace)
        .accessibilityLabel("日历来源与筛选")
    }

    private func scrollBackToNow() {
        returnToNowTrigger += 1
    }

    private func scrollToDate(
        _ targetDate: Date,
        pointsPerSecond: CGFloat,
        animated: Bool
    ) {
#if os(macOS)
        pointerGlideID = nil
#endif
        let rawSeconds = targetDate.timeIntervalSince(dayBounds.lowerBound)
        let clampedSeconds = min(max(0, rawSeconds), totalDaySeconds)
        let targetX = CGFloat(clampedSeconds) * pointsPerSecond
        inspectStart = dayBounds.lowerBound.addingTimeInterval(clampedSeconds)
        if animated {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                scrollPosition.scrollTo(x: targetX)
            }
        } else {
            scrollPosition.scrollTo(x: targetX)
        }
        hasSyncedInitialScroll = true
    }
}

private struct CalendarRibbonTrackCanvas: View {
    let now: Date
    let dayBounds: ClosedRange<Date>
    let segments: [FocusRibbonSegment]
    let busyEvents: [CalendarEvent]
    let conflictOverlapSlices: [DateInterval]
    let activeInspectStart: Date
    let plannedDurationSeconds: TimeInterval
    let evaluation: LoupeWindowEvaluation
    let isNearNow: Bool
    let pointsPerSecond: CGFloat
    let leadingPad: CGFloat
    let totalWidth: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: totalWidth, height: CalendarFocusRibbonView.ribbonHeight)

            hourTickLayer
            busyEventBackgroundLayer
            sessionLayer
            framelessGhostBlockLayer
            busyEventTitleLayer
            nowNeedleLayer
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

            Text(CalendarRibbonFormatter.formatHHmm(hourDate))
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
                .offset(x: xPos + 4, y: 3)
        }
    }

    @ViewBuilder
    private var busyEventBackgroundLayer: some View {
        ForEach(busyEvents) { event in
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
        ForEach(busyEvents) { event in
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
        let ghostEnd = activeInspectStart.addingTimeInterval(plannedDurationSeconds)
        if let span = clampedTrackSpan(start: activeInspectStart, end: ghostEnd), span.width >= 3 {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(ghostFillColor)
                .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight)
                .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)

            ForEach(conflictOverlapSlices, id: \.self) { slice in
                if let overlap = clampedTrackSpan(start: slice.start, end: slice.end), overlap.width >= 1.5 {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(YishiPalette.conflictOverlapFill)
                        DiagonalHatchShape(spacing: 5.5)
                            .stroke(YishiPalette.conflictOverlapHatch, lineWidth: 1.1)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .frame(width: overlap.width, height: CalendarFocusRibbonView.trackHeight)
                    .offset(x: overlap.minX, y: CalendarFocusRibbonView.trackTopY)
                }
            }

            if !isNearNow {
                Capsule()
                    .fill(anchorMarkerColor)
                    .frame(width: 1.75, height: CalendarFocusRibbonView.trackHeight)
                    .offset(x: span.minX - 0.875, y: CalendarFocusRibbonView.trackTopY)
            }
        }
    }

    private var nowNeedleLayer: some View {
        let nowX = leadingPad + xOffset(for: now)
        return VStack(spacing: 0) {
            Circle()
                .fill(YishiPalette.focus)
                .frame(width: 4.5, height: 4.5)
            Capsule()
                .fill(YishiPalette.focus)
                .frame(width: 2, height: CalendarFocusRibbonView.trackHeight + 1)
        }
        .offset(x: nowX - 2.25, y: CalendarFocusRibbonView.rulerBandHeight - 1)
        .allowsHitTesting(false)
    }

    private var ghostFillColor: Color {
        switch evaluation {
        case .free:
            return YishiPalette.ghostFreeFill
        case .conflict:
            return YishiPalette.ghostConflictFill
        case .past:
            return YishiPalette.caliperNeutralFill
        }
    }

    private var anchorMarkerColor: Color {
        switch evaluation {
        case .free:
            return YishiPalette.quadrantQ2Accent.opacity(0.75)
        case .conflict:
            return YishiPalette.focus.opacity(0.85)
        case .past:
            return Color.secondary.opacity(0.60)
        }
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
