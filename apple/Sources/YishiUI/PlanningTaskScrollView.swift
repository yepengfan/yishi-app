import SwiftUI
import YishiCore

extension EnvironmentValues {
    @Entry var scheduleTaskToReveal: Binding<UUID?>?
    @Entry var planningReminderPresentation: Binding<PlanningReminderPresentation> = .constant(.init())
}

/// What Tasks shows without an open task. The radar and the header of the list wait for one.
struct PlanningEmptyTasks: View {
    let title: String
    let onAdd: () -> Void

    /// Nil while a task is open.
    init?(engine: PomodoroEngine, plan: [PlannedTaskEvaluation], onAdd: @escaping () -> Void) {
        guard plan.isEmpty else { return nil }
        title = engine.hasCompletedTasks
            ? String(localized: "All done", bundle: .module)
            : String(localized: "No tasks yet", bundle: .module)
        self.onAdd = onAdd
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "square.grid.2x2")
        } actions: {
            Button(String(localized: "New Task", bundle: .module), action: onAdd)
                .buttonStyle(.borderedProminent)
                .tint(YishiPalette.focus)
                #if os(iOS)
                // Without a description the system puts the button right below the title.
                .padding(.top, 14)
                #endif
        }
        .padding(.top, 20)
    }
}

#if DEBUG
public extension EnvironmentValues {
    @Entry var planningTestClock: ManualFocusClock?
}

struct PlanningTestClockToolbar: ToolbarContent {
    @Environment(\.calendar) private var calendar
    @Environment(\.planningTestClock) private var clock

    var body: some ToolbarContent {
        if let clock {
            ToolbarItem {
                Button {
                    if let midnight = calendar.dateInterval(of: .day, for: clock.now())?.end {
                        clock.set(midnight)
                        // The system posts the day change on a background thread too.
                        DispatchQueue.global().async {
                            NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
                        }
                    }
                } label: {
                    Image(systemName: "calendar.badge.clock")
                }
                .accessibilityLabel(Text("Advance Test Day", bundle: .module))
                .accessibilityIdentifier("task-test-advance-day")
            }
        }
    }
}
#endif

enum PlanningScrollTarget: Hashable {
    case top
    case candidates
    case later
    case task(UUID)
    case laterTask(UUID)

    var isTaskReveal: Bool {
        switch self {
        case .task, .laterTask: true
        default: false
        }
    }

    static func afterUserInteraction(pending: Self?, scrollingTo destination: Self? = nil) -> Self? {
        if let destination { return destination }
        return pending?.isTaskReveal == true ? nil : pending
    }

    var anchor: UnitPoint {
        switch self {
        case .top, .later: .top
        case .candidates, .task, .laterTask: .center
        }
    }
}

#if os(macOS)
private struct PlanningLaterRowPosition: PreferenceKey {
    static let coordinateSpace = "planning-task-list-content"
    static let defaultValue: CGFloat? = nil

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

extension EnvironmentValues {
    /// Whether another page of the same stack lies over this one.
    @Entry var isCoveredByPage = false
}

/// Returns a scroll view to its place after another page covered it. A covered page grows into the room of the toolbar,
/// so a list at its end would otherwise move by that much.
private struct KeepsPlaceUnderPage: ViewModifier {
    private struct Geometry: Equatable {
        let offset: CGFloat
        let height: CGFloat
    }

    @MainActor private final class Place {
        var current: CGFloat = 0
        var covered: CGFloat?
    }

    @Environment(\.isCoveredByPage) private var isCovered
    @State private var place = Place()
    @Binding var position: ScrollPosition

    func body(content: Content) -> some View {
        content
            .onChange(of: isCovered) { _, isCovered in
                if isCovered { place.covered = place.current }
            }
            .onScrollGeometryChange(
                for: Geometry.self,
                // A scroll position counts from below the inset at the top.
                of: { Geometry(offset: $0.contentOffset.y + $0.contentInsets.top, height: $0.containerSize.height) },
                action: { old, new in
                    guard !isCovered else { return }
                    // The list gets its own height back just after the page has gone.
                    if let covered = place.covered, old.height != new.height {
                        position.scrollTo(y: covered)
                    } else {
                        place.current = new.offset
                    }
                    place.covered = nil
                }
            )
    }
}

struct PlanningTaskScrollView<Header: View, Rows: View, Footer: View>: View {
    private struct ScrollExtent: Equatable {
        var viewportHeight: CGFloat = 0
        var contentHeight: CGFloat = 0
    }

    private struct LaterScrollRequest: Equatable {
        let id: UUID
        let offset: CGFloat
        let extent: ScrollExtent
    }

    @Binding var target: PlanningScrollTarget?
    let onUserInteraction: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let rows: () -> Rows
    @ViewBuilder let footer: () -> Footer

    @State private var position = ScrollPosition()
    @State private var extent = ScrollExtent()
    @State private var laterRowCenter: CGFloat?

    private var laterScrollRequest: LaterScrollRequest? {
        guard case .laterTask(let id) = target, let laterRowCenter,
              extent.viewportHeight > 0, extent.contentHeight >= laterRowCenter else { return nil }
        let offset = max(0, laterRowCenter - extent.viewportHeight / 2)
        return LaterScrollRequest(id: id, offset: offset, extent: extent)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    header()
                    Color.clear.frame(height: 0).id(PlanningScrollTarget.top).accessibilityHidden(true)
                    VStack(spacing: 0) {
                        LazyVStack(spacing: 0, content: rows)
                        footer()
                    }
                    .simultaneousGesture(TapGesture().onEnded(onUserInteraction))
                    .padding(.trailing, 4)
                }
                .coordinateSpace(name: PlanningLaterRowPosition.coordinateSpace)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollPosition($position)
            .modifier(KeepsPlaceUnderPage(position: $position))
            .onScrollGeometryChange(
                for: ScrollExtent.self,
                of: { ScrollExtent(viewportHeight: $0.containerSize.height, contentHeight: $0.contentSize.height) },
                action: { _, extent in self.extent = extent }
            )
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .decelerating {
                    onUserInteraction()
                }
            }
            .onPreferenceChange(PlanningLaterRowPosition.self) { laterRowCenter = $0 }
            .task(id: laterScrollRequest) {
                guard let request = laterScrollRequest else { return }
                // The disclosure reports its child frames before the native scroll view settles its content size.
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, target == .laterTask(request.id) else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    position.scrollTo(y: request.offset)
                }
                target = nil
            }
            .accessibilityIdentifier("task-planning-scroll")
            .onChange(of: target, initial: true) { _, target in
                guard let target else { return }
                if case .laterTask = target { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    if case .task(let id) = target {
                        proxy.scrollTo(id, anchor: .center)
                    } else {
                        proxy.scrollTo(target, anchor: target.anchor)
                    }
                }
                self.target = nil
            }
        }
    }
}
#endif

struct PlanningLaterDisclosure<Rows: View>: View {
    @Environment(\.locale) private var locale

    let count: Int
    @Binding var isExpanded: Bool
    let isHighlighted: Bool
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        #if os(iOS)
        PlanningDisclosureRows(isExpanded: $isExpanded, id: .later, label: label, rows: rows)
        #else
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 0, content: rows)
                .padding(.top, 4)
        } label: {
            label
        }
        .tint(.secondary)
        .padding(.bottom, 8)
        .id(PlanningScrollTarget.later)
        #endif
    }

    private var label: PlanningDisclosureLabel {
        PlanningDisclosureLabel(
            title: Text(verbatim: PlanningFormatting.laterSectionTitle(count: count, locale: locale)),
            highlightLabel: isHighlighted
                ? Text("Later · \(count), recently updated", bundle: .module)
                : nil
        )
    }
}

extension View {
    /// Ends a highlight by itself.
    func clearing(_ highlight: Binding<UUID?>, after seconds: Double) -> some View {
        task(id: highlight.wrappedValue) {
            guard highlight.wrappedValue != nil else { return }
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { highlight.wrappedValue = nil }
        }
    }

    /// Places a view as one plain row of the task list, with the space below it.
    func planningListRow(horizontal: CGFloat = 16, spacing: CGFloat = 8) -> some View {
        // The space is part of the row, because a list keeps the insets a row had before a reorder.
        padding(.bottom, spacing)
        #if os(iOS)
            .listRowInsets(EdgeInsets(top: 0, leading: horizontal, bottom: 0, trailing: horizontal))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        #endif
    }

    /// Lifts only the rounded card, not its full-width list row, in the iOS reorder and context menu previews.
    func planningCardPreviewShape() -> some View {
        #if os(iOS)
        contentShape(
            [.dragPreview, .contextMenuPreview],
            RoundedRectangle(cornerRadius: PlanningRowPlace.cornerRadius, style: .continuous)
        )
        #else
        self
        #endif
    }

    /// Reports where a Later row sits so the macOS scroll view can center it.
    @ViewBuilder
    func reportsLaterRowPosition(_ isReported: Bool) -> some View {
        #if os(macOS)
        background {
            if isReported {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: PlanningLaterRowPosition.self,
                        value: geometry.frame(in: .named(PlanningLaterRowPosition.coordinateSpace)).midY
                    )
                }
            }
        }
        #else
        self
        #endif
    }
}

struct PlanningDisclosureLabel: View {
    let title: Text
    var highlightLabel: Text?

    var body: some View {
        title
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(highlightLabel == nil ? .secondary : YishiPalette.focus)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 7)
            .background(highlightLabel == nil ? .clear : YishiPalette.focus.opacity(0.15), in: .rect(cornerRadius: 8))
            .accessibilityLabel(highlightLabel ?? title)
    }
}
