import SwiftUI
import YishiCore

struct CalendarRibbonTrack: View {
    let now: Date
    let nowMarkerColor: Color
    let dayBounds: ClosedRange<Date>
    let segments: [FocusRibbonSegment]
    let events: [CalendarEvent]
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
            eventBackgroundLayer
            sessionLayer
            framelessGhostBlockLayer
            eventTitleLayer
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
    private var eventBackgroundLayer: some View {
        ForEach(events, id: \.occurrenceID) { event in
            if let span = clampedTrackSpan(start: event.startDate, end: event.endDate), span.width >= 3 {
                let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
                let isFree = event.availability == .free
                ZStack {
                    if isFree {
                        shape.strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 0.85, dash: [3, 2]))
                    } else {
                        shape.fill(YishiPalette.calendarBusyFill)
                        DiagonalHatchShape(spacing: 6)
                            .stroke(YishiPalette.calendarBusyHatch, lineWidth: 0.9)
                            .clipShape(shape)
                        shape.stroke(YishiPalette.calendarBusyStroke, lineWidth: 0.85)
                    }
                }
                .frame(width: span.width, height: CalendarFocusRibbonView.trackHeight)
                .offset(x: span.minX, y: CalendarFocusRibbonView.trackTopY)
            }
        }
    }

    @ViewBuilder
    private var eventTitleLayer: some View {
        ForEach(events, id: \.occurrenceID) { event in
            if let span = clampedTrackSpan(start: event.startDate, end: event.endDate), span.width >= 34 {
                let isFree = event.availability == .free
                Text(event.title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(isFree ? Color.secondary : YishiPalette.calendarBusyInk)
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
                    .fill(nowMarkerColor.opacity(0.25))
                    .frame(width: 1, height: CalendarFocusRibbonView.ribbonHeight)
            }
            Circle()
                .fill(nowMarkerColor)
                .frame(width: 4.5, height: 4.5)
                .offset(y: 4)
        }
        .animation(YishiPalette.timerAccentAnimation, value: nowMarkerColor)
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
