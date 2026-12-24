import EventKit
import SwiftUI
import YishiCore

struct ScheduleScreenView: View {
    @Environment(\.calendar) private var systemCalendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var pointsPerHour: CGFloat = 96

    let engine: PomodoroEngine
    let rendersInspector: Bool
    let onOpenTask: (UUID) -> Void

    @Bindable var state: ScheduleScreenState
    @State private var calendarChanges = 0
    @State private var showsDatePicker = false
    #if os(iOS)
    @State private var pagePosition = ScrollPosition(idType: Date.self)
    @State private var isPaging = false
    #endif

    private struct CalendarRequest: Equatable {
        let interval: DateInterval
        let changes: Int
        let scenePhase: ScenePhase
    }

    private var calendar: Calendar {
        var calendar = systemCalendar
        calendar.timeZone = timeZone
        return calendar
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = engine.currentDate
            if let bounds = calendar.dateInterval(of: .day, for: state.daySelection.day(at: now, calendar: calendar)) {
                let model = projection(bounds: bounds, now: now)
                if rendersInspector {
                    breakdown(model, showsTasks: bounds.start <= now)
                } else {
                    mainContent(model, bounds: bounds, now: now)
                }
            }
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .task {
            guard !rendersInspector, !state.controller.isDemoMode else { return }
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                calendarChanges += 1
            }
        }
    }

    private func mainContent(_ model: ScheduleDay, bounds: DateInterval, now: Date) -> some View {
        let isToday = state.daySelection.isToday(at: now, calendar: calendar)
        let range = calendarLoadRange(for: bounds)
        return dayContent(model, bounds: bounds, now: now, isToday: isToday)
            // The Today animation belongs to the toolbar. On the day content it would slide the pages again.
            .transaction(value: bounds.start) { $0.animation = nil }
            .navigationTitle(YishiTab.schedule.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            .toolbar(removing: .title)
            .focusedSceneValue(\.scheduleCommands, commandActions)
            #endif
            .toolbar { dayToolbar(day: bounds.start, isToday: isToday) }
            .task(id: CalendarRequest(interval: range, changes: calendarChanges, scenePhase: scenePhase)) {
                await load(range)
            }
    }

    private func projection(bounds: DateInterval, now: Date) -> ScheduleDay {
        let events = state.loadedDays?.includes(bounds) == true ? state.loadedDays?.events ?? [] : []
        let titles = Dictionary(uniqueKeysWithValues: engine.tasks.map { ($0.id, $0.title) })
        return ScheduleDay(
            day: bounds.start, now: now, calendar: calendar, events: events,
            hiddenCalendarIDs: engine.hiddenCalendarIDs, sessions: engine.sessions, activeSession: engine.activeSession,
            taskTitles: titles
        )
    }

    private func load(_ range: DateInterval) async {
        let authorization = state.controller.scheduleAuthorization
        let events = await state.controller.loadScheduleEvents(in: range)
        guard !Task.isCancelled else { return }
        state.loadedDays = ScheduleScreenState.LoadedDays(interval: range, authorization: authorization, events: events)
    }

    private func titleWithDate(_ day: Date) -> some View {
        ScheduleToolbarTitle(day: day, calendar: calendar, showsDatePicker: $showsDatePicker, onSelect: changeDay)
    }

    @ToolbarContentBuilder
    private func dayToolbar(day: Date, isToday: Bool) -> some ToolbarContent {
        #if os(macOS)
        ToolbarItemGroup(placement: .navigation) {
            // One content host keeps the text button and both arrows on the same native glass background.
            HStack(spacing: 0) {
                dayArrow("chevron.backward", title: Text("Previous Day", bundle: .module), id: "schedule-previous", offset: -1)
                if !isToday { todayButton }
                dayArrow("chevron.forward", title: Text("Next Day", bundle: .module), id: "schedule-next", offset: 1)
            }
            .buttonStyle(.borderless)
            .tint(.primary)
        }
        .sharedBackgroundVisibility(.visible)
        ToolbarItem(placement: .navigation) { titleWithDate(day) }
            .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItem(placement: .principal) { titleWithDate(day) }
            .sharedBackgroundVisibility(.hidden)
        // Keep the toolbar host mounted so its glass can resize as Today fades.
        ToolbarItem(placement: .topBarTrailing) {
            trailingControls(isToday: isToday)
        }
        #endif
    }

    #if os(iOS)
    private func trailingControls(isToday: Bool) -> some View {
        HStack(spacing: 16) {
            if !isToday {
                todayButton
            }
            Button {
                state.showsBreakdown = true
            } label: {
                Label(String(localized: "Time by Task", bundle: .module), systemImage: "list.bullet")
                    .labelStyle(.iconOnly)
                    .frame(width: 36, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityIdentifier("schedule-breakdown-open")
        }
        .padding(.trailing, isToday ? 0 : 2)
        .buttonStyle(.borderless)
    }
    #endif

    #if os(macOS)
    private func dayArrow(_ symbol: String, title: Text, id: String, offset: Int) -> some View {
        Button {
            moveDay(offset)
        } label: {
            Label { title } icon: { Image(systemName: symbol) }
                .labelStyle(.iconOnly)
                .imageScale(.large)
                .frame(width: 36, height: 36)
                .contentShape(.rect)
        }
        .accessibilityIdentifier(id)
    }
    #endif

    private var todayButton: some View {
        Button {
            returnToToday()
        } label: {
            Text("Today", bundle: .module)
                .fixedSize()
                #if os(iOS)
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .frame(minHeight: 44)
                .contentShape(.rect)
                #else
                .padding(.horizontal, 8)
                .frame(minHeight: 36)
                .contentShape(.rect)
                #endif
        }
        .accessibilityIdentifier("schedule-today")
        .transition(.opacity)
    }

    #if os(macOS)
    private var commandActions: ScheduleCommandActions {
        ScheduleCommandActions(
            previous: { moveDay(-1) }, next: { moveDay(1) },
            today: returnToToday, showPicker: { showsDatePicker = true }
        )
    }
    #endif

    @ViewBuilder
    private func dayContent(_ model: ScheduleDay, bounds: DateInterval, now: Date, isToday: Bool) -> some View {
        #if os(macOS)
        dayTimeline(model, bounds: bounds, now: now, isToday: isToday) {
            timelineContent(model, bounds: bounds, now: isToday ? now : nil)
                .id(bounds.start)
        }
        #else
        dayTimeline(model, bounds: bounds, now: now, isToday: isToday) {
            pagingTimeline(model, bounds: bounds, now: now)
        }
            .accessibilityAction(named: Text("Previous Day", bundle: .module)) { moveDay(-1) }
            .accessibilityAction(named: Text("Next Day", bundle: .module)) { moveDay(1) }
            .sheet(item: $state.detail) { item in
                NavigationStack {
                    detailContent(item, in: model)
                        .navigationTitle(item.isEvent ? YishiTab.schedule.title : "")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            if item.isEvent {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button(role: .close) { state.detail = nil }
                                        .accessibilityIdentifier("schedule-detail-done")
                                }
                            } else {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button(String(localized: "Done", bundle: .module)) { state.detail = nil }
                                        .accessibilityIdentifier("schedule-detail-done")
                                }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $state.showsBreakdown) {
                NavigationStack {
                    breakdown(model, showsTasks: bounds.start <= now)
                        .navigationTitle(String(localized: "Time by Task", bundle: .module))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(String(localized: "Done", bundle: .module)) { state.showsBreakdown = false }
                                    .accessibilityIdentifier("schedule-breakdown-done")
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
        #endif
    }

    private func breakdown(_ model: ScheduleDay, showsTasks: Bool) -> some View {
        ScheduleBreakdown(
            model: model, selection: $state.highlightedTask, detail: $state.detail,
            showsTasks: showsTasks, showsEvents: Self.showsInspector,
            detailContent: { detailContent($0, in: model) }
        )
    }

    #if os(iOS)
    private func adjacentDays(to day: DateInterval) -> [DateInterval] {
        [-1, 0, 1].compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: day.start) else { return nil }
            return calendar.dateInterval(of: .day, for: date)
        }
    }

    private func pagingTimeline(_ model: ScheduleDay, bounds: DateInterval, now: Date) -> some View {
        let days = adjacentDays(to: bounds)
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(days, id: \.start) { day in
                    let current = day == bounds
                    let pageModel = current ? model : projection(bounds: day, now: now)
                    timelineContent(pageModel, bounds: day, now: calendar.isDate(day.start, inSameDayAs: now) ? now : nil)
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(!current)
                }
            }
            .scrollTargetLayout()
        }
        .accessibilityIdentifier("schedule-pager")
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .defaultScrollAnchor(.center, for: .initialOffset)
        .scrollPosition($pagePosition, anchor: .center)
        .onChange(of: bounds.start, initial: true) { _, date in pagePosition.scrollTo(id: date, anchor: .center) }
        .onScrollPhaseChange { _, phase, context in
            if phase == .interacting { isPaging = true }
            guard phase == .idle, isPaging else { return }
            isPaging = false
            let geometry = context.geometry
            let width = geometry.containerSize.width
            guard width > 0 else { return }
            // At rest the viewport center identifies the snapped page, even before the bound position updates.
            let page = Int((geometry.visibleRect.midX / width).rounded(.down))
            let index = layoutDirection == .rightToLeft ? days.count - 1 - page : page
            guard days.indices.contains(index), days[index] != bounds else { return }
            changeDay(to: days[index].start)
        }
    }
    #endif

    private func calendarLoadRange(for day: DateInterval) -> DateInterval {
        #if os(iOS)
        let days = adjacentDays(to: day)
        return DateInterval(start: days.first?.start ?? day.start, end: days.last?.end ?? day.end)
        #else
        return day
        #endif
    }

    private func dayTimeline<Timeline: View>(
        _ model: ScheduleDay, bounds: DateInterval, now: Date, isToday: Bool, @ViewBuilder timeline: () -> Timeline
    ) -> some View {
        let loaded = state.loadedDays?.includes(bounds) == true ? state.loadedDays : nil
        let reference = isToday ? now : loaded.map { _ in firstBlock(in: model, bounds: bounds) }
        return ScheduleTimelineScroll(
            bounds: bounds, pointsPerHour: pointsPerHour, reference: reference,
            nowRequest: state.daySelection.nowRequests, saved: $state.timelinePosition, timeline: timeline()
        ) {
            pinnedHeader(model, isFuture: bounds.start > now, authorization: loaded?.authorization)
        }
    }

    private func timelineContent(_ model: ScheduleDay, bounds: DateInterval, now: Date?) -> some View {
        ScheduleTimelineView(
            model: model, bounds: bounds, now: now, calendar: calendar,
            pointsPerHour: pointsPerHour, selection: state.highlightedTask,
            detail: $state.detail, detailContent: { detailContent($0, in: model) }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }

    private static var showsInspector: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    private func firstBlock(in model: ScheduleDay, bounds: DateInterval) -> Date {
        [model.events.first?.interval.start, model.focus.first?.interval.start].compactMap { $0 }.min()
            ?? calendar.date(bySettingHour: 6, minute: 0, second: 0, of: bounds.start)
            ?? bounds.start
    }

    private func pinnedHeader(
        _ model: ScheduleDay, isFuture: Bool, authorization: CalendarAuthorizationState?
    ) -> some View {
        VStack(spacing: 12) {
            ScheduleSummaryView(
                model: model, authorization: authorization ?? state.controller.scheduleAuthorization,
                isFuture: isFuture
            )
            calendarAccess
            ScheduleTimelineView.columnHeaders
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var calendarAccess: some View {
        switch state.controller.scheduleAuthorization {
        case .fullAccess:
            EmptyView()
        case .notDetermined:
            Button(String(localized: "Allow Calendar Access", bundle: .module)) {
                Task {
                    await state.controller.requestAccess(for: engine.currentDate)
                    calendarChanges += 1
                }
            }
            .buttonStyle(.bordered)
        case .denied, .restricted, .writeOnly:
            HStack {
                Text("Calendar Access Is Off", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(String(localized: "Open Settings", bundle: .module), action: CalendarFilterSheet.openSystemSettings)
                    .buttonStyle(.bordered)
            }
        }
    }

    private func moveDay(_ offset: Int) {
        let now = engine.currentDate
        var selection = state.daySelection
        selection.step(offset, now: now, calendar: calendar)
        changeDay(to: selection, now: now)
    }

    private func changeDay(to day: Date) {
        let now = engine.currentDate
        var selection = state.daySelection
        selection.select(day, now: now, calendar: calendar)
        changeDay(to: selection, now: now)
    }

    private func changeDay(to selection: ScheduleDaySelection, now: Date) {
        changeDay(toToday: selection.isToday(at: now, calendar: calendar), now: now) { state.daySelection = selection }
    }

    private func returnToToday() {
        changeDay(toToday: true, now: engine.currentDate) { state.daySelection.returnToToday() }
    }

    private func changeDay(toToday isToday: Bool, now: Date, _ change: () -> Void) {
        let animation = ScheduleScreenState.todayButtonAnimation(
            from: state.daySelection.isToday(at: now, calendar: calendar), to: isToday, reduceMotion: reduceMotion
        )
        withAnimation(animation, change)
        clearDayInteraction()
    }

    private func clearDayInteraction() {
        state.highlightedTask = nil
        state.detail = nil
    }

    private func detailContent(_ item: ScheduleDetail, in model: ScheduleDay) -> ScheduleDetailView {
        let refreshed: ScheduleDetail = if case .focus(let block) = item,
                                            let live = model.focus.first(where: { $0.id == block.id }) {
            .focus(live)
        } else {
            item
        }
        return ScheduleDetailView(
            detail: refreshed, engine: engine, loadEventDetails: state.controller.loadScheduleDetails,
            onOpenTask: { taskID in
                state.detail = nil
                onOpenTask(taskID)
            },
            onClose: { state.detail = nil }
        )
    }
}
