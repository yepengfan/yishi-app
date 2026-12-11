import Charts
import SwiftUI
import YishiCore

/// Rolling 6-hour focus ribbon built purely with Apple's Swift Charts.
public struct FocusRibbon6hView: View {
    private let segments: [FocusRibbonSegment]
    private let now: Date

    @State private var inspectedSegment: FocusRibbonSegment?
    @State private var hoveredSegmentID: UUID?

    public init(segments: [FocusRibbonSegment], now: Date) {
        self.segments = segments
        self.now = now
    }

    private var windowBounds: ClosedRange<Date> {
        RollingFocusWindow.bounds(endingAt: now)
    }

    public var body: some View {
        Chart {
            ForEach(segments) { segment in
                RectangleMark(
                    xStart: .value(String(localized: "Start", bundle: .module), segment.clippedStart),
                    xEnd: .value(String(localized: "End", bundle: .module), segment.clippedEnd),
                    yStart: .value(String(localized: "Bottom", bundle: .module), 0.16),
                    yEnd: .value(String(localized: "Top", bundle: .module), 0.84)
                )
                .foregroundStyle(color(for: segment))
                .cornerRadius(4)
            }

            RuleMark(
                x: .value(String(localized: "Now", bundle: .module), now),
                yStart: .value(String(localized: "Bottom", bundle: .module), 0.16),
                yEnd: .value(String(localized: "Top", bundle: .module), 0.84)
            )
            .foregroundStyle(YishiPalette.focus)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .chartXScale(domain: windowBounds)
        .chartYScale(domain: 0.0...1.0)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 1)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.secondary.opacity(0.18))
                AxisValueLabel(format: .dateTime.hour(.defaultDigits(amPM: .abbreviated)))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Color.secondary)
            }
        }
        .chartPlotStyle { plotArea in
            plotArea
                .background(
                    Color.primary.opacity(0.045),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { value in
                                guard let date = resolveDate(
                                    at: value.location,
                                    proxy: proxy,
                                    geometry: geometry
                                ) else {
                                    return
                                }
                                inspectedSegment = RollingFocusWindow.segment(at: date, in: segments)
                            }
                    )
                    #if os(macOS)
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            if let date = resolveDate(at: location, proxy: proxy, geometry: geometry) {
                                hoveredSegmentID = RollingFocusWindow.segment(at: date, in: segments)?.id
                            } else {
                                hoveredSegmentID = nil
                            }
                        case .ended:
                            hoveredSegmentID = nil
                        }
                    }
                    #endif
            }
        }
        .frame(height: 62)
        .popover(item: $inspectedSegment, arrowEdge: .bottom) { segment in
            SegmentDetailPopover(segment: segment)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Last 6 hours focus timeline", bundle: .module))
        .accessibilityValue(String(localized: "\(segments.count) focus sessions", bundle: .module))
    }

    private func color(for segment: FocusRibbonSegment) -> Color {
        let isHovered = hoveredSegmentID == segment.id
        switch segment.kind {
        case .completed:
            return Color.primary.opacity(isHovered ? 0.88 : 0.68)
        case .interrupted:
            return Color.secondary.opacity(isHovered ? 0.45 : 0.28)
        case .active:
            return YishiPalette.focus
        }
    }

    private func resolveDate(
        at location: CGPoint,
        proxy: ChartProxy,
        geometry: GeometryProxy
    ) -> Date? {
        guard let anchor = proxy.plotFrame else { return nil }
        let plotRect = geometry[anchor]
        let relativeX = location.x - plotRect.origin.x
        guard relativeX >= 0, relativeX <= plotRect.width else { return nil }
        return proxy.value(atX: relativeX, as: Date.self)
    }
}

private struct SegmentDetailPopover: View {
    let segment: FocusRibbonSegment

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: statusSymbol)
                    .font(.caption)
                    .foregroundStyle(statusColor)
                Text(segment.taskTitle)
                    .font(.headline)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Text(timeRangeText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(FocusText.compactMinutes(segment.roundedActualMinutes))
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.primary)
            }
        }
        .padding(14)
        .frame(minWidth: 210, alignment: .leading)
    }

    private var timeRangeText: String {
        let start = segment.originalStart.formatted(date: .omitted, time: .shortened)
        if segment.isLive {
            return String(localized: "\(start) - Now", bundle: .module)
        }
        return FocusText.timeRange(segment.originalStart, segment.originalEnd)
    }

    private var statusSymbol: String {
        switch segment.kind {
        case .completed:
            return "checkmark.circle.fill"
        case .interrupted:
            return "circle.dashed"
        case .active:
            return "flame.fill"
        }
    }

    private var statusColor: Color {
        switch segment.kind {
        case .completed:
            return .primary
        case .interrupted:
            return .secondary
        case .active:
            return YishiPalette.focus
        }
    }
}
