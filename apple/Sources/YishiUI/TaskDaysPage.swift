import SwiftUI
import YishiCore

/// A page of its own that Tasks opens from its last card.
public enum TasksSubpage: String, Hashable, Sendable {
    case later
    case completed

    var title: LocalizedStringResource {
        let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
        return switch self {
        case .later: LocalizedStringResource("Later", bundle: bundle)
        case .completed: LocalizedStringResource("Completed", bundle: bundle)
        }
    }

    @ViewBuilder fileprivate var emptyLabel: some View {
        switch self {
        case .later: Label(String(localized: "No later tasks", bundle: .module), systemImage: "calendar")
        case .completed: Label(String(localized: "No completed tasks", bundle: .module), systemImage: "checkmark.circle")
        }
    }
}

/// The last card of Tasks. Each of its rows opens a page and is hidden while that page has nothing.
struct TasksSubpageLinks: View {
    let laterCount: Int
    let hasCompletedTasks: Bool
    let isLaterHighlighted: Bool
    let open: (TasksSubpage) -> Void

    var body: some View {
        let count = (laterCount > 0 ? 1 : 0) + (hasCompletedTasks ? 1 : 0)
        if laterCount > 0 {
            TasksSubpageLink(
                page: .later, count: laterCount, place: PlanningRowPlace(index: 0, count: count),
                isHighlighted: isLaterHighlighted
            ) { open(.later) }
            .id(PlanningScrollTarget.later)
        }
        if hasCompletedTasks {
            TasksSubpageLink(page: .completed, place: PlanningRowPlace(index: count - 1, count: count)) { open(.completed) }
        }
    }
}

private struct TasksSubpageLink: View {
    @Environment(\.locale) private var locale

    let page: TasksSubpage
    var count: Int?
    let place: PlanningRowPlace
    var isHighlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(page.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let count {
                    Text(count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .font(.subheadline)
            .padding(.horizontal, PlanningRowPlace.horizontalPadding)
            .padding(.vertical, 13)
            .planningCard(place, isSelected: isHighlighted)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityIdentifier("tasks-\(page.rawValue)")
        .planningListRow(spacing: place.isLast ? 8 : 0)
    }

    private var accessibilityLabel: Text {
        count.map { Text(verbatim: PlanningFormatting.laterSectionTitle(count: $0, locale: locale)) } ?? Text(page.title)
    }
}

struct TaskSearch: Equatable {
    var text = ""
    var isActive = false
}

/// What the Later and the Completed page share around their tasks: title, search and undo.
///
/// Both show in one frame, so one can take the place of the other. Each with its own search field would put two into
/// the toolbar of a Mac window for a moment, and AppKit accepts only one.
struct TasksSubpageFrame<Content: View>: View {
    @State private var search = TaskSearch()
    @State private var last: TasksSubpage?

    /// The page to show. The last one stays on screen while it leaves.
    let page: TasksSubpage?
    let engine: PomodoroEngine
    @ViewBuilder let content: (TasksSubpage, Binding<TaskSearch>) -> Content

    var body: some View {
        Group {
            if let shown = page ?? last {
                content(shown, $search)
                    .navigationTitle(Text(shown.title))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { UndoPill(engine: engine, page: .tasks) }
        .background(YishiPalette.canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $search.text, isPresented: $search.isActive, placement: .navigationBarDrawer(displayMode: .always)
        )
        #else
        .searchable(text: $search.text, isPresented: $search.isActive, placement: .toolbar)
        #endif
        .onChange(of: page, initial: true) { _, page in
            guard let page, page != last else { return }
            last = page
            search = TaskSearch()
        }
    }
}

/// Tasks that a page brings into view and lights up for a moment.
struct TaskReveal: Equatable {
    let id = UUID()
    let taskIDs: [UUID]
}

/// The tasks of the Later or the Completed page under their days.
struct TaskDaysPage<Item: Identifiable & Sendable, Row: View>: View where Item.ID == UUID {
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var position = ScrollPosition()
    @State private var today: Date

    let page: TasksSubpage
    let engine: PomodoroEngine
    @Binding var search: TaskSearch
    let reveal: TaskReveal?
    /// The days with the tasks that match a search text.
    let days: (String, Date, Calendar) -> [TaskDay<Item>]
    let row: (Item, PlanningRowPlace, Date, Calendar) -> Row

    init(
        page: TasksSubpage, engine: PomodoroEngine, search: Binding<TaskSearch>, reveal: TaskReveal? = nil,
        days: @escaping (String, Date, Calendar) -> [TaskDay<Item>],
        @ViewBuilder row: @escaping (Item, PlanningRowPlace, Date, Calendar) -> Row
    ) {
        self.page = page
        self.engine = engine
        _search = search
        self.reveal = reveal
        self.days = days
        self.row = row
        _today = State(initialValue: engine.currentDate)
    }

    private var pageCalendar: Calendar {
        var calendar = calendar
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        let calendar = pageCalendar
        ScrollViewReader { proxy in
            TimelineView(.periodic(from: calendar.startOfDay(for: today), by: 60)) { _ in
                content(now: engine.currentDate, calendar: calendar)
            }
            // The page opens at the task instead of scrolling to it. A new page first has no height. This is the height
            // with the safe area, so the undo pill and the keyboard do not move the list again.
            .background {
                Color.clear
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height in
                        if height > 0, let first = reveal?.taskIDs.first { proxy.scrollTo(first, anchor: .center) }
                    })
                    .ignoresSafeArea()
            }
            .onChange(of: search.text) { _, search in
                if search.isEmpty, let reveal { scroll(to: reveal, proxy) } else { position.scrollTo(edge: .top) }
            }
            .onChange(of: reveal) { _, reveal in
                guard let reveal else { return }
                let shown = days(search.text, engine.currentDate, calendar).flatMap(\.tasks)
                if shown.contains(where: { reveal.taskIDs.contains($0.id) }) {
                    scroll(to: reveal, proxy)
                } else {
                    // A search that hides the task ends.
                    search = TaskSearch()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = engine.currentDate } }
        .onReceive(CalendarChange.publisher) { _ in today = engine.currentDate }
    }

    private func scroll(to reveal: TaskReveal, _ proxy: ScrollViewProxy) {
        guard let first = reveal.taskIDs.first else { return }
        withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(first, anchor: .center) }
    }

    private func content(now: Date, calendar: Calendar) -> some View {
        let days = days(search.text, now, calendar)
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(days) { day in
                    Section {
                        ForEach(Array(day.tasks.enumerated()), id: \.element.id) { index, task in
                            row(task, PlanningRowPlace(index: index, count: day.tasks.count), now, calendar)
                        }
                    } header: {
                        Text(verbatim: PlanningFormatting.dayTitle(day.day, relativeTo: now, calendar: calendar))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.top, 14)
                            .padding(.bottom, 8)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        #if os(iOS)
        .swipeActionsContainer()
        #endif
        .scrollPosition($position)
        .accessibilityIdentifier("\(page.rawValue)-tasks-scroll")
        .overlay {
            if days.isEmpty { emptyState(isSearch: !self.days("", now, calendar).isEmpty) }
        }
    }

    @ViewBuilder
    private func emptyState(isSearch: Bool) -> some View {
        if isSearch {
            ContentUnavailableView.search(text: search.text)
        } else {
            ContentUnavailableView { page.emptyLabel }
        }
    }
}
