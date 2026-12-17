import SwiftUI
import YishiCore

struct ScheduleTimelineView: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @ScaledMetric(relativeTo: .caption2) private var nowLabelHeight: CGFloat = 14

    let model: ScheduleDay
    let bounds: DateInterval
    let now: Date?
    let calendar: Calendar
    let pointsPerHour: CGFloat
    let selection: UUID?
    @Binding var detail: ScheduleDetail?
    let detailContent: (ScheduleDetail) -> ScheduleDetailView

    private static let gutter: CGFloat = 58
    private static let columnGap: CGFloat = 10
    private static let secondsPerHour: TimeInterval = 3600
    private let topPadding: CGFloat = 11

    static var columnHeaders: some View {
        HStack(spacing: columnGap) {
            columnTitle(Text("Calendar", bundle: .module))
                .accessibilityIdentifier("schedule-calendar-column")
            columnTitle(Text("Timed", bundle: .module))
        }
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.secondary)
        .padding(.leading, gutter)
    }

    private static func columnTitle(_ title: Text) -> some View {
        title.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    static func landingHour(
        near date: Date, in bounds: DateInterval, viewportHeight: CGFloat, pointsPerHour: CGFloat
    ) -> Int {
        let visibleHours = viewportHeight / pointsPerHour
        let referenceHour = date.timeIntervalSince(bounds.start) / secondsPerHour
        let preferred = (referenceHour - visibleHours / 2).rounded(.down)
        // Keep the entire viewport within the day so scroll clamping cannot split the top label.
        let lastUnclamped = (bounds.duration / secondsPerHour - visibleHours).rounded(.down)
        return Int(max(0, min(preferred, lastUnclamped)))
    }

    var body: some View {
        let hours = Int(ceil(bounds.duration / Self.secondsPerHour))
        ticks(hours: hours)
            .overlay(alignment: .topLeading) {
                if let now {
                    nowLine(now)
                        .offset(y: topPadding + position(now) - nowLabelHeight / 2)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                HStack(alignment: .top, spacing: Self.columnGap) {
                    track(model.events, interval: \.interval, block: calendarBlock)
                    track(model.focus, interval: \.interval, block: focusBlock)
                }
                .overlay {
                    Rectangle().fill(.quaternary).frame(width: 1)
                        .allowsHitTesting(false)
                }
                .padding(.leading, Self.gutter)
                .padding(.top, topPadding)
            }
    }

    private func ticks(hours: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(0...hours, id: \.self) { hour in
                let date = min(bounds.end, bounds.start.addingTimeInterval(Double(hour) * Self.secondsPerHour))
                let overlapsNow = now.map { abs(position($0) - position(date)) < nowLabelHeight } ?? false
                ZStack(alignment: .topLeading) {
                    HStack(alignment: .center, spacing: 6) {
                        if overlapsNow {
                            Color.clear.frame(width: Self.gutter - 6)
                                .accessibilityHidden(true)
                        } else {
                            Text(FocusText.time(date, calendar: calendar))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .frame(width: Self.gutter - 6, alignment: .leading)
                                .accessibilityIdentifier("schedule-hour-\(hour)")
                        }
                        Rectangle().fill(.quaternary).frame(height: 1)
                    }
                    .frame(height: topPadding * 2)
                }
                .frame(height: hour == hours ? topPadding * 2 : tickHeight(hour), alignment: .top)
                .id(hour)
            }
        }
    }

    private func tickHeight(_ hour: Int) -> CGFloat {
        min(Self.secondsPerHour, bounds.duration - Double(hour) * Self.secondsPerHour) / Self.secondsPerHour * pointsPerHour
    }

    private func track<Item: Identifiable, Block: View>(
        _ items: [Item], interval: KeyPath<Item, DateInterval>, @ViewBuilder block: @escaping (Item, CGFloat) -> Block
    ) -> some View {
        let layout = ScheduleTrackLayout.positions(items, interval: interval)
        return GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                ForEach(layout) { slot in
                    let inset: CGFloat = 2
                    let width = geometry.size.width / Double(slot.laneCount)
                    let horizontalOffset = width * Double(slot.lane)
                    let range = slot.item[keyPath: interval]
                    let height = max(1, position(range.end) - position(range.start))
                    block(slot.item, height)
                        .frame(width: max(1, width - inset), height: height)
                        .offset(x: layoutDirection == .leftToRight ? horizontalOffset : -horizontalOffset,
                                y: position(range.start))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func calendarBlock(_ item: ScheduleDay.Event, height: CGFloat) -> some View {
        let event = item.event
        let tint = YishiPalette.scheduleCalendarTint(event)
        let target = ScheduleDetail.event(event, inInspector: false)
        return Button { detail = target } label: {
            blockLabel(event.title, interval: item.interval, height: height)
                .background(item.isFree ? Color.clear : tint.opacity(0.23), in: .rect(cornerRadius: 5))
                .background { markerBackdrop(for: item.interval) }
                .overlay {
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(tint.opacity(item.isFree ? 0.8 : 0.48), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(event.title)
        .accessibilityValue(ScheduleFormatting.timeRange(event.startDate, event.endDate, calendar: calendar))
        .accessibilityIdentifier("schedule-event-\(event.id)")
        .schedulePopover(for: target.id, selection: $detail, content: detailContent)
    }

    private func focusBlock(_ item: ScheduleDay.Focus, height: CGFloat) -> some View {
        let target = ScheduleDetail.focus(item)
        let highlighted = selection == item.taskID
        let fill = RoundedRectangle(cornerRadius: 5)
        return Button { detail = target } label: {
            blockLabel(item.title, interval: item.interval, height: height)
                .background {
                    focusTint(item, height: height)
                        .clipShape(fill)
                }
                .overlay {
                    fill.strokeBorder(YishiPalette.focus.opacity(highlighted ? 1 : 0.6), lineWidth: highlighted ? 2 : 1)
                }
                .opacity(selection == nil || highlighted ? 1 : 0.27)
                .background { markerBackdrop(for: item.interval) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(ScheduleDetailView.label(for: item.status))
        .accessibilityAddTraits(highlighted ? .isSelected : [])
        .accessibilityIdentifier("schedule-focus-\(item.status)")
        .schedulePopover(for: target.id, selection: $detail, content: detailContent)
    }

    @ViewBuilder
    private func markerBackdrop(for interval: DateInterval) -> some View {
        if let now, interval.contains(now) {
            RoundedRectangle(cornerRadius: 5).fill(YishiPalette.canvasBackground)
        }
    }

    private func focusTint(_ item: ScheduleDay.Focus, height: CGFloat) -> some View {
        let regularHeight = item.overrunStart.map {
            min(height, max(0, position($0) - position(item.interval.start)))
        } ?? height
        return VStack(spacing: 0) {
            YishiPalette.focus.opacity(0.25).frame(height: regularHeight)
            YishiPalette.overrun.opacity(0.3).frame(height: height - regularHeight)
        }
    }

    private func blockLabel(_ title: String, interval: DateInterval, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            if height >= 40 {
                Text(ScheduleFormatting.timeRange(interval.start, interval.end, calendar: calendar))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, height >= 24 ? 4 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: height >= 24 ? .topLeading : .leading)
        .opacity(height < 12 ? 0 : 1)
        .clipped()
        .contentShape(Rectangle())
    }

    private func nowLine(_ now: Date) -> some View {
        HStack(spacing: 0) {
            Text(FocusText.time(now, calendar: calendar))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(YishiPalette.focus)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: Self.gutter - 8, alignment: .leading)
                .background(YishiPalette.canvasBackground)
            Circle().fill(YishiPalette.focus).frame(width: 8, height: 8)
            Rectangle().fill(YishiPalette.focus).frame(height: 1)
        }
        .frame(height: nowLabelHeight)
        .accessibilityLabel(Text("Now", bundle: .module))
        .accessibilityValue(FocusText.time(now, calendar: calendar))
        .accessibilityIdentifier("schedule-now-line")
    }

    private func position(_ date: Date) -> CGFloat {
        date.timeIntervalSince(bounds.start) / Self.secondsPerHour * pointsPerHour
    }
}

private enum ScheduleTrackLayout {
    struct Slot<Item: Identifiable>: Identifiable {
        let item: Item
        let lane: Int
        var laneCount: Int
        var id: Item.ID { item.id }
    }

    static func positions<Item: Identifiable>(_ items: [Item], interval: KeyPath<Item, DateInterval>) -> [Slot<Item>] {
        var slots: [Slot<Item>] = []
        var groupStart = 0
        var laneEnds: [Date] = []
        for item in items {
            let range = item[keyPath: interval]
            if laneEnds.allSatisfy({ $0 <= range.start }) {
                finish(&slots, from: groupStart, laneCount: laneEnds.count)
                groupStart = slots.count
                laneEnds.removeAll(keepingCapacity: true)
            }
            let lane = laneEnds.firstIndex { $0 <= range.start } ?? laneEnds.count
            if lane == laneEnds.count {
                laneEnds.append(range.end)
            } else {
                laneEnds[lane] = range.end
            }
            slots.append(Slot(item: item, lane: lane, laneCount: 1))
        }
        finish(&slots, from: groupStart, laneCount: laneEnds.count)
        return slots
    }

    private static func finish<Item>(_ slots: inout [Slot<Item>], from start: Int, laneCount: Int) {
        for index in start..<slots.count { slots[index].laneCount = laneCount }
    }
}
