import EventKit
import SwiftUI
import YishiCore

struct ScheduleScreenView: View {
    @Environment(\.calendar) private var systemCalendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.scenePhase) private var scenePhase

    let engine: PomodoroEngine
    let onOpenTask: (UUID) -> Void

    @State private var controller: CalendarTimelineController
    @State private var selectedDay: Date?
    @State private var highlightedTask: UUID?
    @State private var loadedDay: LoadedDay?
    @State private var calendarChanges = 0
    @State private var scrollDay: Date?
    @State private var detail: ScheduleDetail?
    @State private var showsBreakdown = true
    #if os(iOS)
    @State private var systemEvent: EKEvent?
    @State private var calendarEventMissing = false
    @State private var systemEventRequested = false
    #endif

    private struct LoadedDay {
        let interval: DateInterval
        let authorization: CalendarAuthorizationState
        let events: [CalendarEvent]
    }

    private struct CalendarRequest: Equatable {
        let interval: DateInterval
        let changes: Int
        let scenePhase: ScenePhase
    }

    init(engine: PomodoroEngine, calendarController: CalendarTimelineController?, onOpenTask: @escaping (UUID) -> Void) {
        self.engine = engine
        self.onOpenTask = onOpenTask
        _controller = State(initialValue: calendarController ?? CalendarTimelineController())
        #if os(iOS)
        _showsBreakdown = State(initialValue: false)
        #endif
    }

    private var calendar: Calendar {
        var calendar = systemCalendar
        calendar.timeZone = timeZone
        return calendar
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = engine.currentDate
            if let bounds = calendar.dateInterval(of: .day, for: selectedDay ?? now) {
                let model = projection(bounds: bounds, now: now)
                dayContent(model, bounds: bounds, now: now)
                    .task(id: CalendarRequest(interval: bounds, changes: calendarChanges, scenePhase: scenePhase)) {
                        await load(bounds)
                    }
            }
        }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        .navigationTitle(YishiTab.schedule.title)
        #if os(iOS)
        .toolbarVisibility(.hidden, for: .navigationBar)
        #else
        .toolbar(removing: .title)
        #endif
        .task {
            guard !controller.isDemoMode else { return }
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                calendarChanges += 1
            }
        }
    }

    private func projection(bounds: DateInterval, now: Date) -> ScheduleDay {
        let events = loadedDay?.interval == bounds ? loadedDay?.events ?? [] : []
        let titles = Dictionary(uniqueKeysWithValues: engine.tasks.map { ($0.id, $0.title) })
        return ScheduleDay(
            day: bounds.start, now: now, calendar: calendar, events: events,
            hiddenCalendarIDs: engine.hiddenCalendarIDs, sessions: engine.sessions, activeSession: engine.activeSession,
            taskTitles: titles
        )
    }

    private func load(_ bounds: DateInterval) async {
        let authorization = controller.scheduleAuthorization
        let events = await controller.loadScheduleEvents(in: bounds)
        guard !Task.isCancelled else { return }
        loadedDay = LoadedDay(interval: bounds, authorization: authorization, events: events)
    }

    @ViewBuilder
    private func dayContent(_ model: ScheduleDay, bounds: DateInterval, now: Date) -> some View {
        let isToday = calendar.isDate(bounds.start, inSameDayAs: now)
        let breakdown = ScheduleBreakdown(
            model: model, selection: $highlightedTask, detail: $detail,
            showsTasks: bounds.start <= now, showsEvents: Self.showsInspector,
            detailContent: { detailContent($0, in: model) }
        )
        let timeline = dayTimeline(model, bounds: bounds, now: now, isToday: isToday)
        #if os(macOS)
        timeline.inspector(isPresented: $showsBreakdown) {
            breakdown.inspectorColumnWidth(min: 250, ideal: 280, max: 380)
        }
        .toolbar {
            ToolbarItem {
                Button(String(localized: "Show Breakdown", bundle: .module), systemImage: "sidebar.trailing") {
                    showsBreakdown.toggle()
                }
            }
        }
        #else
        timeline
            .sheet(item: $detail, onDismiss: presentSystemEvent) { item in
                NavigationStack {
                    detailContent(item, in: model)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(String(localized: "Done", bundle: .module)) { detail = nil }
                                    .accessibilityIdentifier("schedule-detail-done")
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showsBreakdown) {
                NavigationStack {
                    breakdown
                        .navigationTitle(String(localized: "Time by Task", bundle: .module))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(String(localized: "Done", bundle: .module)) { showsBreakdown = false }
                                    .accessibilityIdentifier("schedule-breakdown-done")
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $calendarPresentation) { presentation in
                ScheduleSystemEventView(event: presentation.event)
            }
            .alert(String(localized: "Event Unavailable", bundle: .module), isPresented: $calendarEventMissing) {
                Button(String(localized: "OK", bundle: .module), role: .cancel) {}
            }
        #endif
    }

    private func dayTimeline(_ model: ScheduleDay, bounds: DateInterval, now: Date, isToday: Bool) -> some View {
        let scrollReady = isToday || loadedDay?.interval == bounds
        return ScrollViewReader { proxy in
            let scroll = ScrollView {
                let grid = ScheduleTimelineView(
                    model: model, bounds: bounds, now: isToday ? now : nil, calendar: calendar,
                    selection: highlightedTask, detail: $detail, detailContent: { detailContent($0, in: model) }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
                #if os(iOS)
                grid
                #else
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        grid
                    } header: {
                        header(model, bounds: bounds, isToday: isToday)
                    }
                }
                #endif
            }
            .accessibilityIdentifier("schedule-scroll")
            Group {
                #if os(iOS)
                VStack(spacing: 0) {
                    header(model, bounds: bounds, isToday: isToday)
                    scroll
                }
                #else
                scroll
                #endif
            }
            .task(id: scrollReady ? bounds.start : nil) {
                guard scrollReady, scrollDay != bounds.start else { return }
                // Give the new day's tick anchors a layout pass before positioning the view.
                await Task.yield()
                guard !Task.isCancelled else { return }
                let reference = isToday ? now : firstBlock(in: model, bounds: bounds)
                proxy.scrollTo(ScheduleTimelineView.hourIndex(of: reference, in: bounds), anchor: .center)
                scrollDay = bounds.start
            }
        }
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

    private func header(_ model: ScheduleDay, bounds: DateInterval, isToday: Bool) -> some View {
        VStack(spacing: 12) {
            Text("Schedule", bundle: .module)
                .font(.largeTitle.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HStack {
                dayButton(
                    String(localized: "Previous Day", bundle: .module), symbol: "chevron.backward", offset: -1, bounds: bounds
                )
                Text(
                    bounds.start,
                    format: Date.FormatStyle(calendar: calendar, timeZone: timeZone)
                        .weekday(.abbreviated).month(.abbreviated).day()
                )
                    .font(.headline.monospacedDigit())
                    .accessibilityIdentifier("schedule-date")
                dayButton(String(localized: "Next Day", bundle: .module), symbol: "chevron.forward", offset: 1, bounds: bounds)
                Spacer(minLength: 0)
                if !isToday {
                    Button(String(localized: "Today", bundle: .module)) { changeDay(to: nil) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("schedule-today")
                }
            }

            ScheduleSummaryView(
                model: model, authorization: loadedDay?.authorization ?? controller.scheduleAuthorization,
                isFuture: bounds.start > engine.currentDate, showsBreakdownButton: !Self.showsInspector,
                onBreakdown: { showsBreakdown = true }
            )
            calendarAccess
            ScheduleTimelineView.columnHeaders
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(YishiPalette.canvasBackground)
    }

    @ViewBuilder
    private var calendarAccess: some View {
        switch controller.scheduleAuthorization {
        case .fullAccess:
            EmptyView()
        case .notDetermined:
            Button(String(localized: "Allow Calendar Access", bundle: .module)) {
                Task {
                    await controller.requestAccess(for: engine.currentDate)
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

    private func dayButton(
        _ title: String, symbol: String, offset: Int, bounds: DateInterval
    ) -> some View {
        Button {
            guard let date = calendar.date(byAdding: .day, value: offset, to: bounds.start) else { return }
            changeDay(to: calendar.isDate(date, inSameDayAs: engine.currentDate) ? nil : date)
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: 32, minHeight: 32)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(offset < 0 ? "schedule-previous" : "schedule-next")
    }

    private func changeDay(to day: Date?) {
        selectedDay = day
        highlightedTask = nil
        detail = nil
    }

    private func detailContent(_ item: ScheduleDetail, in model: ScheduleDay) -> ScheduleDetailView {
        let refreshed: ScheduleDetail = if case .focus(let block) = item,
                                            let live = model.focus.first(where: { $0.id == block.id }) {
            .focus(live)
        } else {
            item
        }
        return ScheduleDetailView(
            detail: refreshed, engine: engine, canOpenCalendar: !controller.isDemoMode,
            onOpenTask: { taskID in
                detail = nil
                onOpenTask(taskID)
            },
            onOpenEvent: openCalendar,
            onClose: { detail = nil }
        )
    }

    private func openCalendar(_ event: CalendarEvent) {
        #if os(iOS)
        systemEventRequested = true
        systemEvent = controller.scheduleOccurrence(event)
        detail = nil
        #else
        ScheduleSystemCalendar.open()
        #endif
    }

    #if os(iOS)
    @State private var calendarPresentation: ScheduleSystemEventPresentation?

    private func presentSystemEvent() {
        if let systemEvent {
            calendarPresentation = ScheduleSystemEventPresentation(event: systemEvent)
            systemEventRequested = false
            self.systemEvent = nil
        } else if systemEventRequested {
            systemEventRequested = false
            calendarEventMissing = true
        }
    }
    #endif
}
