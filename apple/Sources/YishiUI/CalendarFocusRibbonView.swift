import SwiftUI
import YishiCore

/// Morphing Unified Liquid Glass Zoomable Timeline Ribbon (100% Native Liquid Glass).
/// - Idle state: ultra-clean 6-hour rolling Liquid Glass capsule (`~2h` past + `~4h` future,
///   height 36pt) with quiet hour labels below and a trailing circular Liquid Glass `calendar`
///   button inside a single `GlassEffectContainer`, matching the bottom native `TabView`.
///   Readout stays hidden unless a conflict exists.
/// - Expanded state: whole ribbon morphs seamlessly via `.glassEffectID` + `.matchedGeometry`
///   into a unified 3.5-hour Liquid Glass magnifier ruler (`height: 76pt`, `cornerRadius: 22`)
///   with native `.scrollEdgeEffectStyle(.soft, for: .horizontal)` inertial horizontal scrolling
///   and a floating Liquid Glass Readout Capsule positioned strictly 8pt below the bar.
enum RibbonGlassID: String, Hashable, Sendable {
    case timelineBar
    case calendarButton
    case readoutCapsule
}

public struct CalendarFocusRibbonView: View {
    private static let idleBarHeight: CGFloat = 36
    private static let idleTrackHorizontalInset: CGFloat = 8
    private static let idleLabelHeight: CGFloat = 14
    static let idleRowSpacing: CGFloat = 10
    static let readoutGap: CGFloat = 8
    static let glassContainerSpacing: CGFloat = 6

    @Namespace private var glassNamespace

    private let now: Date
    private let sessions: [FocusSession]
    private let segments: [FocusRibbonSegment]
    private let busyEvents: [CalendarEvent]
    private let plannedDurationSeconds: TimeInterval
    private let calendarAuthorized: Bool
    @Binding private var isExpanded: Bool
    private let onOpenCalendarSheet: () -> Void
    private let initialDemoInspectOffsetMinutes: Double?

    @State private var inspectStart: Date
    @State private var scrollTargetDate: Date
    @State private var scrollTriggerID: Int = 0
    @State private var appliedDemoExpansion = false

    public init(
        now: Date,
        sessions: [FocusSession],
        segments: [FocusRibbonSegment],
        busyEvents: [CalendarEvent],
        plannedDurationSeconds: TimeInterval,
        calendarAuthorized: Bool,
        isExpanded: Binding<Bool>,
        onOpenCalendarSheet: @escaping () -> Void,
        initialDemoInspectOffsetMinutes: Double? = nil
    ) {
        self.now = now
        self.sessions = sessions
        self.segments = segments
        self.busyEvents = busyEvents
        self.plannedDurationSeconds = plannedDurationSeconds
        self.calendarAuthorized = calendarAuthorized
        self._isExpanded = isExpanded
        self.onOpenCalendarSheet = onOpenCalendarSheet
        self.initialDemoInspectOffsetMinutes = initialDemoInspectOffsetMinutes

        let initialTarget = initialDemoInspectOffsetMinutes.map { now.addingTimeInterval($0 * 60) } ?? now
        self._inspectStart = State(initialValue: initialTarget)
        self._scrollTargetDate = State(initialValue: initialTarget)
    }

    private var dayBounds: ClosedRange<Date> {
        DayTimelineEngine.dayBounds(
            for: now,
            events: busyEvents,
            sessions: sessions
        )
    }

    private var freeSlots: [FreeFocusSlot] {
        DayTimelineEngine.freeFocusSlots(
            from: now,
            dayEnd: dayBounds.upperBound,
            busyEvents: busyEvents,
            minimumMinutes: 10
        )
    }

    private var activeInspectStart: Date {
        isExpanded ? inspectStart : now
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

    private var shouldShowReadout: Bool {
        DayTimelineEngine.shouldShowReadout(
            isExpanded: isExpanded,
            evaluation: evaluation
        )
    }

    private var isNearNow: Bool {
        DayTimelineEngine.shouldAutoCollapseOnRelease(
            inspectStart: activeInspectStart,
            now: now
        )
    }

    public var body: some View {
        GlassEffectContainer(spacing: Self.glassContainerSpacing) {
            VStack(spacing: Self.readoutGap) {
                if isExpanded {
                    CalendarRibbonExpandedBar(
                        now: now,
                        dayBounds: dayBounds,
                        segments: allDaySegments,
                        busyEvents: busyEvents,
                        freeSlots: freeSlots,
                        plannedDurationSeconds: plannedDurationSeconds,
                        evaluation: evaluation,
                        inspectStart: $inspectStart,
                        initialScrollTarget: scrollTargetDate,
                        scrollTriggerID: scrollTriggerID,
                        glassNamespace: glassNamespace,
                        glassID: .timelineBar,
                        onScrollSettled: handleScrollSettled
                    )
                } else {
                    idleRibbonRow
                }

                if shouldShowReadout {
                    CalendarRibbonReadoutCapsule(
                        inspectStart: activeInspectStart,
                        durationSeconds: plannedDurationSeconds,
                        evaluation: evaluation,
                        isExpanded: isExpanded,
                        isNearNow: isNearNow,
                        glassNamespace: glassNamespace,
                        glassID: .readoutCapsule,
                        onReturnToNow: collapseToNow,
                        onCollapse: collapseToNow
                    )
                }
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: isExpanded)
        .animation(.spring(response: 0.30, dampingFraction: 0.88), value: shouldShowReadout)
        .onChange(of: isExpanded) { _, expanded in
            if !expanded {
                inspectStart = now
                scrollTargetDate = now
            }
        }
        .onAppear {
            if let offsetMinutes = initialDemoInspectOffsetMinutes, !appliedDemoExpansion {
                appliedDemoExpansion = true
                let target = now.addingTimeInterval(offsetMinutes * 60)
                scrollTargetDate = target
                inspectStart = target
                isExpanded = true
            }
        }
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

    private var idleRibbonRow: some View {
        HStack(alignment: .top, spacing: Self.idleRowSpacing) {
            VStack(spacing: 4) {
                idleTimelineBar
                idleHourLabels
            }

            calendarFilterButton
        }
    }

    private var idleTimelineBar: some View {
        let idleBounds = DayTimelineEngine.idleWindowBounds(around: now)
        let idleSpan = idleBounds.upperBound.timeIntervalSince(idleBounds.lowerBound)

        return GeometryReader { proxy in
            let inset = Self.idleTrackHorizontalInset
            let trackWidth = max(1, proxy.size.width - inset * 2)
            let pps = trackWidth / CGFloat(idleSpan)

            ZStack(alignment: .leading) {
                Color.clear

                idleHourGridlines(bounds: idleBounds, pps: pps)
                idleFreeSlotLayer(bounds: idleBounds, pps: pps)
                idleSessionLayer(bounds: idleBounds, pps: pps)
                idleBusyEventLayer(bounds: idleBounds, pps: pps)
                idleGhostFootprint(bounds: idleBounds, pps: pps)

                let nowX = CGFloat(now.timeIntervalSince(idleBounds.lowerBound)) * pps
                Capsule()
                    .fill(YishiPalette.focus)
                    .frame(width: 2, height: Self.idleBarHeight - 10)
                    .offset(x: nowX - 1)
            }
            .frame(width: trackWidth, height: Self.idleBarHeight, alignment: .leading)
            .padding(.horizontal, inset)
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onTapGesture {
                expandAtNow()
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        guard !isExpanded else { return }
                        let shiftSeconds = -Double(value.translation.width) / Double(max(0.001, pps))
                        let target = now.addingTimeInterval(shiftSeconds)
                        expand(at: target)
                    }
            )
        }
        .frame(height: Self.idleBarHeight)
        .glassEffect(.regular.interactive(), in: Capsule())
        .glassEffectID(RibbonGlassID.timelineBar, in: glassNamespace)
        .glassEffectTransition(.matchedGeometry)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("日历与专注时间轴")
        .accessibilityValue(
            CalendarRibbonFormatter.readoutText(
                start: now,
                durationSeconds: plannedDurationSeconds,
                evaluation: evaluation
            )
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("轻点或拖动以展开 3.5 小时精密时间尺")
    }

    @ViewBuilder
    private func idleHourGridlines(bounds: ClosedRange<Date>, pps: CGFloat) -> some View {
        let ticks = CalendarRibbonFormatter.hourTicks(in: bounds)
        ForEach(ticks, id: \.self) { hourDate in
            let xPos = CGFloat(hourDate.timeIntervalSince(bounds.lowerBound)) * pps
            Rectangle()
                .fill(Color.secondary.opacity(0.14))
                .frame(width: 0.5, height: Self.idleBarHeight - 12)
                .offset(x: xPos)
        }
    }

    @ViewBuilder
    private func idleFreeSlotLayer(bounds: ClosedRange<Date>, pps: CGFloat) -> some View {
        ForEach(freeSlots) { slot in
            if let span = clampedSpan(start: slot.startDate, end: slot.endDate, in: bounds, pps: pps),
               span.width >= 4 {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(YishiPalette.freeSlotFill.opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(
                                YishiPalette.freeSlotStroke.opacity(0.65),
                                style: StrokeStyle(lineWidth: 0.9, dash: [3, 2.5])
                            )
                    )
                    .frame(width: span.width, height: Self.idleBarHeight - 10)
                    .offset(x: span.minX)
            }
        }
    }

    @ViewBuilder
    private func idleSessionLayer(bounds: ClosedRange<Date>, pps: CGFloat) -> some View {
        ForEach(segments) { segment in
            if let span = clampedSpan(start: segment.clippedStart, end: segment.clippedEnd, in: bounds, pps: pps),
               span.width >= 2 {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(idleSegmentColor(for: segment.kind))
                    .frame(width: span.width, height: Self.idleBarHeight - 10)
                    .offset(x: span.minX)
            }
        }
    }

    @ViewBuilder
    private func idleBusyEventLayer(bounds: ClosedRange<Date>, pps: CGFloat) -> some View {
        ForEach(busyEvents) { event in
            if let span = clampedSpan(start: event.startDate, end: event.endDate, in: bounds, pps: pps),
               span.width >= 2.5 {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(YishiPalette.calendarBusyFill)
                    DiagonalHatchShape(spacing: 6)
                        .stroke(YishiPalette.calendarBusyHatch, lineWidth: 0.9)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(YishiPalette.calendarBusyStroke, lineWidth: 0.9)
                }
                .frame(width: span.width, height: Self.idleBarHeight - 10)
                .offset(x: span.minX)
            }
        }
    }

    @ViewBuilder
    private func idleGhostFootprint(bounds: ClosedRange<Date>, pps: CGFloat) -> some View {
        let end = now.addingTimeInterval(plannedDurationSeconds)
        if let span = clampedSpan(start: now, end: end, in: bounds, pps: pps), span.width >= 3 {
            let isConflict: Bool = {
                if case .conflict = evaluation { return true }
                return false
            }()
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isConflict ? YishiPalette.conflictFill : YishiPalette.freeSlotFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(
                            isConflict ? YishiPalette.focus.opacity(0.9) : YishiPalette.quadrantQ2Accent.opacity(0.8),
                            style: isConflict
                                ? StrokeStyle(lineWidth: 1.3)
                                : StrokeStyle(lineWidth: 1.1, dash: [3, 2.5])
                        )
                )
                .frame(width: span.width, height: Self.idleBarHeight - 8)
                .offset(x: span.minX)
        }
    }

    private var idleHourLabels: some View {
        let idleBounds = DayTimelineEngine.idleWindowBounds(around: now)
        let idleSpan = idleBounds.upperBound.timeIntervalSince(idleBounds.lowerBound)
        let ticks = CalendarRibbonFormatter.hourTicks(in: idleBounds)

        return GeometryReader { proxy in
            let inset = Self.idleTrackHorizontalInset
            let trackWidth = max(1, proxy.size.width - inset * 2)
            let pps = trackWidth / CGFloat(idleSpan)
            ZStack(alignment: .topLeading) {
                ForEach(ticks, id: \.self) { hourDate in
                    let xPos = inset + CGFloat(hourDate.timeIntervalSince(idleBounds.lowerBound)) * pps
                    if xPos >= 18 && xPos <= proxy.size.width - 18 {
                        Text(CalendarRibbonFormatter.formatHHmm(hourDate))
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .position(x: xPos, y: Self.idleLabelHeight / 2)
                    }
                }
            }
        }
        .frame(height: Self.idleLabelHeight)
        .allowsHitTesting(false)
    }

    private var calendarFilterButton: some View {
        Button(action: onOpenCalendarSheet) {
            Image(systemName: "calendar")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(calendarAuthorized ? .primary : .secondary)
                .frame(width: Self.idleBarHeight, height: Self.idleBarHeight)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .glassEffectID(RibbonGlassID.calendarButton, in: glassNamespace)
        .glassEffectTransition(.materialize)
        .accessibilityLabel("日历来源与筛选")
    }

    private func expandAtNow() {
        expand(at: now)
    }

    private func expand(at targetDate: Date) {
        let clamped = min(max(dayBounds.lowerBound, targetDate), dayBounds.upperBound)
        scrollTargetDate = clamped
        inspectStart = clamped
        scrollTriggerID += 1
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isExpanded = true
        }
    }

    private func collapseToNow() {
        scrollTargetDate = now
        inspectStart = now
        scrollTriggerID += 1
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isExpanded = false
        }
    }

    private func handleScrollSettled(_ settledDate: Date) {
        if DayTimelineEngine.shouldAutoCollapseOnRelease(inspectStart: settledDate, now: now) {
            collapseToNow()
        }
    }

    private func clampedSpan(
        start: Date,
        end: Date,
        in bounds: ClosedRange<Date>,
        pps: CGFloat
    ) -> (minX: CGFloat, width: CGFloat)? {
        let clampedStart = max(start, bounds.lowerBound)
        let clampedEnd = min(end, bounds.upperBound)
        guard clampedEnd > clampedStart else { return nil }
        let minX = CGFloat(clampedStart.timeIntervalSince(bounds.lowerBound)) * pps
        let width = CGFloat(clampedEnd.timeIntervalSince(clampedStart)) * pps
        return (minX, width)
    }

    private func idleSegmentColor(for kind: FocusRibbonSegment.Kind) -> Color {
        switch kind {
        case .completed:
            return Color.primary.opacity(0.68)
        case .interrupted:
            return Color.secondary.opacity(0.28)
        case .active:
            return YishiPalette.focus
        }
    }
}
