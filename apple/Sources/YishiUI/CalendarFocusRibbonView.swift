import SwiftUI
import YishiCore

/// Glass effect identifiers shared across the zero-modal Liquid Glass ribbon family.
enum RibbonGlassID: String, Hashable, Sendable {
    case collapseButton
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
    private let ribbonEvents: [CalendarEvent]
    private let inspection: RibbonInspection
    private let calendarAuthorized: Bool
    private let nowMarkerColor: Color
    private let onOpenCalendarSheet: () -> Void
    private let onCollapse: (() -> Void)?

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
        ribbonEvents: [CalendarEvent],
        inspectStart: Binding<Date>,
        inspection: RibbonInspection,
        calendarAuthorized: Bool,
        nowMarkerColor: Color = YishiPalette.focus,
        onCollapse: (() -> Void)? = nil,
        onOpenCalendarSheet: @escaping () -> Void
    ) {
        self.now = now
        self.sessions = sessions
        self.segments = segments
        self.ribbonEvents = ribbonEvents
        self._inspectStart = inspectStart
        self.inspection = inspection
        self.calendarAuthorized = calendarAuthorized
        self.nowMarkerColor = nowMarkerColor
        self.onOpenCalendarSheet = onOpenCalendarSheet
        self.onCollapse = onCollapse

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
            events: ribbonEvents,
            sessions: sessions
        )
    }

    private var evaluation: LoupeWindowEvaluation {
        DayTimelineEngine.evaluateWindow(
            start: inspection.start,
            durationSeconds: inspection.window.duration,
            now: now,
            busyEvents: ribbonEvents,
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
            let buttonWidth = Self.rowSpacing + Self.ribbonHeight
            let projectionWidth = row.size.width - buttonWidth * (onCollapse == nil ? 1 : 2)
            HStack(spacing: Self.rowSpacing) {
                if let onCollapse {
                    GlassEffectContainer {
                        glassButton(symbol: "chevron.down", tint: .primary, id: .collapseButton, action: onCollapse)
                            .accessibilityLabel(Text("Collapse Timer", bundle: .module))
                            .accessibilityIdentifier("collapse-timer")
                    }
                }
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
        .accessibilityRepresentation {
            CalendarRibbonAccessibility(
                inspection: inspection,
                evaluation: evaluation,
                ribbonEvents: ribbonEvents,
                bounds: dayBounds
            )
        }
    }

    @ViewBuilder
    private func timelineContent(layout: DayTimelineEngine.RibbonScrollLayout) -> some View {
        let track = CalendarRibbonTrack(
            now: now,
            nowMarkerColor: nowMarkerColor,
            dayBounds: dayBounds,
            segments: allDaySegments,
            events: ribbonEvents,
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
