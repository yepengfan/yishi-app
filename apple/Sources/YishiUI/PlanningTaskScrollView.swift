import SwiftUI
import YishiCore

extension EnvironmentValues {
    @Entry var taskToReveal: Binding<UUID?>?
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
    /// The row that opens the Later page.
    case later
    case task(UUID)

    @MainActor
    func scroll(_ proxy: ScrollViewProxy) {
        switch self {
        case .top: proxy.scrollTo(self, anchor: .top)
        case .candidates: proxy.scrollTo(self, anchor: .center)
        // Scrolls only as far as the row needs to be in view.
        case .later: proxy.scrollTo(self)
        case .task(let id): proxy.scrollTo(id, anchor: .center)
        }
    }
}

#if os(macOS)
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
    @Binding var target: PlanningScrollTarget?
    let onUserInteraction: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let rows: () -> Rows
    @ViewBuilder let footer: () -> Footer

    @State private var position = ScrollPosition()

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
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollPosition($position)
            .modifier(KeepsPlaceUnderPage(position: $position))
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .decelerating {
                    onUserInteraction()
                }
            }
            .accessibilityIdentifier("task-planning-scroll")
            .onChange(of: target, initial: true) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    target.scroll(proxy)
                }
                self.target = nil
            }
        }
    }
}
#endif

extension View {
    /// Ends a highlight by itself.
    func clearing<Value: Equatable>(_ highlight: Binding<Value?>, after seconds: Double) -> some View {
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
}
