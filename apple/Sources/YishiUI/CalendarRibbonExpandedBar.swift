import SwiftUI
import YishiCore

/// Expanded 3.5-hour unified Liquid Glass magnifier ruler with strict 3-band zero-overlap geometry:
/// - Band 1 (`0...22pt`): pure unobstructed ruler ticks & hour labels.
/// - Band 2 (`25...68pt`): busy calendar blocks (with crisp titles when wide enough),
///   Pomodoro blocks, free focus slots, `Now` needle, and fixed precision Pomodoro Caliper.
/// Uses native inertial `ScrollView(.horizontal)` across full day bounds (`06:00` - `24:00`).
struct CalendarRibbonExpandedBar: View {
    static let barHeight: CGFloat = 76
    static let rulerBandHeight: CGFloat = 22
    static let trackTopY: CGFloat = 27
    static let trackHeight: CGFloat = 39

    let now: Date
    let dayBounds: ClosedRange<Date>
    let segments: [FocusRibbonSegment]
    let busyEvents: [CalendarEvent]
    let freeSlots: [FreeFocusSlot]
    let plannedDurationSeconds: TimeInterval
    let evaluation: LoupeWindowEvaluation
    @Binding var inspectStart: Date
    let initialScrollTarget: Date
    let scrollTriggerID: Int
    let onScrollSettled: (Date) -> Void

    @State private var scrollPosition = ScrollPosition(x: 0)
    @State private var hasSyncedInitialScroll = false
    @State private var isProgrammaticScroll = false

    private var totalDaySeconds: TimeInterval {
        max(3600, dayBounds.upperBound.timeIntervalSince(dayBounds.lowerBound))
    }

    var body: some View {
        GeometryReader { proxy in
            let viewportWidth = max(160, proxy.size.width)
            let pointsPerSecond = viewportWidth / (DayTimelineEngine.expandedVisibleHours * 3600.0)
            let caliperAnchorX = viewportWidth * DayTimelineEngine.expandedCaliperAnchorRatio
            let timelineWidth = CGFloat(totalDaySeconds) * pointsPerSecond
            let trailingPad = max(0, viewportWidth - caliperAnchorX)
            let caliperWidth = max(14, CGFloat(plannedDurationSeconds) * pointsPerSecond)

            ZStack(alignment: .topLeading) {
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        rulerAndTrackContent(
                            pointsPerSecond: pointsPerSecond,
                            leadingPad: caliperAnchorX,
                            totalWidth: caliperAnchorX + timelineWidth + trailingPad
                        )
                    }
                    .frame(
                        width: caliperAnchorX + timelineWidth + trailingPad,
                        height: Self.barHeight,
                        alignment: .topLeading
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let tappedSeconds = Double(location.x - caliperAnchorX) / pointsPerSecond
                        let clampedSeconds = min(max(0, tappedSeconds), totalDaySeconds)
                        let targetDate = dayBounds.lowerBound.addingTimeInterval(clampedSeconds)
                        let targetX = CGFloat(clampedSeconds) * pointsPerSecond
                        inspectStart = targetDate
                        isProgrammaticScroll = true
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            scrollPosition.scrollTo(x: targetX)
                        }
                    }
                }
                .scrollPosition($scrollPosition)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.x + geometry.contentInsets.leading
                } action: { _, newOffsetX in
                    guard hasSyncedInitialScroll else { return }
                    let clampedX = min(max(0, newOffsetX), timelineWidth)
                    let seconds = Double(clampedX) / pointsPerSecond
                    let updated = dayBounds.lowerBound.addingTimeInterval(seconds)
                    if abs(updated.timeIntervalSince(inspectStart)) >= 1 {
                        inspectStart = updated
                    }
                }
                .onScrollPhaseChange { oldPhase, newPhase in
                    if newPhase == .interacting {
                        isProgrammaticScroll = false
                    }
                    let wasMoving = oldPhase == .interacting || oldPhase == .decelerating
                    if wasMoving && newPhase == .idle && !isProgrammaticScroll {
                        onScrollSettled(inspectStart)
                    }
                }
                .onAppear {
                    syncScrollPosition(
                        to: initialScrollTarget,
                        pointsPerSecond: pointsPerSecond,
                        animated: false
                    )
                }
                .onChange(of: scrollTriggerID) { _, _ in
                    syncScrollPosition(
                        to: initialScrollTarget,
                        pointsPerSecond: pointsPerSecond,
                        animated: true
                    )
                }

                // Hairline divider separating Band 1 (ruler) from Band 2 (track & caliper).
                Rectangle()
                    .fill(YishiPalette.hairline.opacity(0.65))
                    .frame(width: viewportWidth, height: 0.75)
                    .offset(y: Self.rulerBandHeight)
                    .allowsHitTesting(false)

                // Precision Pomodoro Caliper anchored at ~34% leading edge, strictly inside Band 2.
                caliperOverlay(
                    anchorX: caliperAnchorX,
                    width: caliperWidth
                )
            }
            .frame(width: viewportWidth, height: Self.barHeight)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .frame(height: Self.barHeight)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func syncScrollPosition(
        to targetDate: Date,
        pointsPerSecond: CGFloat,
        animated: Bool
    ) {
        let rawSeconds = targetDate.timeIntervalSince(dayBounds.lowerBound)
        let clampedSeconds = min(max(0, rawSeconds), totalDaySeconds)
        let targetX = CGFloat(clampedSeconds) * pointsPerSecond
        isProgrammaticScroll = true
        inspectStart = dayBounds.lowerBound.addingTimeInterval(clampedSeconds)
        if animated {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                scrollPosition.scrollTo(x: targetX)
            }
        } else {
            scrollPosition.scrollTo(x: targetX)
        }
        hasSyncedInitialScroll = true
    }

    @ViewBuilder
    private func rulerAndTrackContent(
        pointsPerSecond: CGFloat,
        leadingPad: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: totalWidth, height: Self.barHeight)

            rulerTickLayers(pointsPerSecond: pointsPerSecond, leadingPad: leadingPad)
            trackBlockLayers(pointsPerSecond: pointsPerSecond, leadingPad: leadingPad)

            // Matte Terracotta `Now` needle strictly inside Band 2.
            let nowX = leadingPad + xOffset(for: now, pointsPerSecond: pointsPerSecond)
            VStack(spacing: 0) {
                Circle()
                    .fill(YishiPalette.focus)
                    .frame(width: 5, height: 5)
                Rectangle()
                    .fill(YishiPalette.focus)
                    .frame(width: 2, height: Self.trackHeight + 4)
            }
            .offset(x: nowX - 2.5, y: Self.rulerBandHeight + 1)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func rulerTickLayers(pointsPerSecond: CGFloat, leadingPad: CGFloat) -> some View {
        let hourTicks = CalendarRibbonFormatter.hourTicks(in: dayBounds)
        let subTicks = CalendarRibbonFormatter.subHourTicks(in: dayBounds)

        ForEach(hourTicks, id: \.self) { hourDate in
            let xPos = leadingPad + xOffset(for: hourDate, pointsPerSecond: pointsPerSecond)
            Rectangle()
                .fill(Color.secondary.opacity(0.14))
                .frame(width: 0.75, height: Self.barHeight)
                .offset(x: xPos, y: 0)

            Text(CalendarRibbonFormatter.formatHHmm(hourDate))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
                .offset(x: xPos + 4, y: 5)
        }

        ForEach(subTicks, id: \.date) { tick in
            let xPos = leadingPad + xOffset(for: tick.date, pointsPerSecond: pointsPerSecond)
            let tickHeight: CGFloat = tick.isHalfHour ? 7 : 4
            Rectangle()
                .fill(Color.secondary.opacity(tick.isHalfHour ? 0.30 : 0.20))
                .frame(width: tick.isHalfHour ? 1.0 : 0.75, height: tickHeight)
                .offset(x: xPos, y: Self.rulerBandHeight - tickHeight)
        }
    }

    @ViewBuilder
    private func trackBlockLayers(pointsPerSecond: CGFloat, leadingPad: CGFloat) -> some View {
        ForEach(freeSlots) { slot in
            if let rect = clampedBand2Span(
                start: slot.startDate,
                end: slot.endDate,
                leadingPad: leadingPad,
                pointsPerSecond: pointsPerSecond
            ), rect.width >= 6 {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(YishiPalette.freeSlotFill.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                YishiPalette.freeSlotStroke.opacity(0.75),
                                style: StrokeStyle(lineWidth: 1, dash: [3.5, 3])
                            )
                    )
                    .frame(width: rect.width, height: Self.trackHeight)
                    .offset(x: rect.minX, y: Self.trackTopY)
            }
        }

        ForEach(segments) { segment in
            if let rect = clampedBand2Span(
                start: segment.originalStart,
                end: segment.originalEnd,
                leadingPad: leadingPad,
                pointsPerSecond: pointsPerSecond
            ), rect.width >= 2 {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(segmentColor(for: segment.kind))
                    .frame(width: rect.width, height: Self.trackHeight)
                    .offset(x: rect.minX, y: Self.trackTopY)
            }
        }

        ForEach(busyEvents) { event in
            if let rect = clampedBand2Span(
                start: event.startDate,
                end: event.endDate,
                leadingPad: leadingPad,
                pointsPerSecond: pointsPerSecond
            ), rect.width >= 3 {
                busyEventBlock(event: event, width: rect.width)
                    .offset(x: rect.minX, y: Self.trackTopY)
            }
        }
    }

    private func busyEventBlock(event: CalendarEvent, width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(YishiPalette.calendarBusyFill)

            DiagonalHatchShape(spacing: 7)
                .stroke(YishiPalette.calendarBusyHatch, lineWidth: 1)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(YishiPalette.calendarBusyStroke, lineWidth: 1)

            if width >= 40 {
                Text(event.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(YishiPalette.calendarBusyInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
                    .truncationMode(.tail)
                    .padding(.horizontal, 4)
            }
        }
        .frame(width: width, height: Self.trackHeight)
    }

    private func caliperOverlay(anchorX: CGFloat, width: CGFloat) -> some View {
        let strokeColor: Color
        let fillColor: Color
        switch evaluation {
        case .free:
            strokeColor = YishiPalette.quadrantQ2Accent
            fillColor = YishiPalette.freeSlotFill
        case .conflict:
            strokeColor = YishiPalette.focus
            fillColor = YishiPalette.conflictFill
        case .past:
            strokeColor = Color.secondary.opacity(0.72)
            fillColor = YishiPalette.caliperNeutralFill
        }

        return ZStack(alignment: .topLeading) {
            // Hairline downward caret sitting directly on the y=22pt divider (zero overlap with Band 1).
            CaliperCaretShape()
                .fill(strokeColor)
                .frame(width: 7, height: 4)
                .offset(x: anchorX - 3.5, y: Self.rulerBandHeight)

            // Precision caliper frame strictly in Band 2 (y: 25...69pt).
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(strokeColor, lineWidth: 1.85)
                )
                .frame(width: width, height: Self.trackHeight + 4)
                .offset(x: anchorX, y: Self.trackTopY - 2)
        }
        .allowsHitTesting(false)
    }

    private func xOffset(for date: Date, pointsPerSecond: CGFloat) -> CGFloat {
        CGFloat(date.timeIntervalSince(dayBounds.lowerBound)) * pointsPerSecond
    }

    private func clampedBand2Span(
        start: Date,
        end: Date,
        leadingPad: CGFloat,
        pointsPerSecond: CGFloat
    ) -> (minX: CGFloat, width: CGFloat)? {
        let clampedStart = max(start, dayBounds.lowerBound)
        let clampedEnd = min(end, dayBounds.upperBound)
        guard clampedEnd > clampedStart else { return nil }
        let minX = leadingPad + xOffset(for: clampedStart, pointsPerSecond: pointsPerSecond)
        let width = CGFloat(clampedEnd.timeIntervalSince(clampedStart)) * pointsPerSecond
        return (minX, width)
    }

    private func segmentColor(for kind: FocusRibbonSegment.Kind) -> Color {
        switch kind {
        case .completed:
            return Color.primary.opacity(0.66)
        case .interrupted:
            return Color.secondary.opacity(0.28)
        case .active:
            return YishiPalette.focus
        }
    }
}
