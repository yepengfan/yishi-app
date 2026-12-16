import SwiftUI
#if DEBUG
import YishiCore
#endif

extension EnvironmentValues {
    @Entry var planningReminderPresentation: Binding<PlanningReminderPresentation> = .constant(.init())
}

struct PlanningEmptyTasks: View {
    let onAdd: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: "No tasks yet", bundle: .module), systemImage: "square.grid.2x2")
        } description: {
            Text("Add a task to see it on the radar based on its importance and time remaining.", bundle: .module)
        } actions: {
            Button(String(localized: "New Task", bundle: .module), action: onAdd)
                .buttonStyle(.borderedProminent)
                .tint(YishiPalette.focus)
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
    let engine: PomodoroEngine

    var body: some ToolbarContent {
        if let clock {
            if ProcessInfo.processInfo.arguments.contains("--demo-today-order") {
                ToolbarItem {
                    Button {
                        let now = clock.now()
                        let seed = FocusSeedData.makeInitialSnapshot(now: now).tasks[5]
                        _ = engine.addTask(
                            title: seed.title, deadline: now.addingTimeInterval(-60),
                            userOverrideMinutes: 90,
                            select: false
                        )
                    } label: {
                        Image(systemName: "calendar.badge.plus")
                    }
                    .accessibilityLabel(Text("New Task", bundle: .module))
                    .accessibilityIdentifier("task-test-add-due")
                }
            }
            ToolbarItem {
                Button {
                    if let midnight = calendar.dateInterval(of: .day, for: clock.now())?.end {
                        clock.set(midnight)
                        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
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
    case completed
    case completedTask(UUID)
    case task(UUID)
    case laterTask(UUID)

    var isTaskReveal: Bool {
        switch self {
        case .task, .laterTask, .completedTask: true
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
        case .completed: .bottom
        case .candidates, .task, .laterTask, .completedTask: .center
        }
    }
}

struct PlanningLaterRowPosition: PreferenceKey {
    static let coordinateSpace = "planning-task-list-content"
    static let defaultValue: CGFloat? = nil

    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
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
                    VStack(spacing: 8) {
                        LazyVStack(spacing: 8, content: rows)
                        footer()
                    }
                    .simultaneousGesture(TapGesture().onEnded(onUserInteraction))
                    #if os(iOS)
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    #else
                    .padding(.trailing, 4)
                    #endif
                }
                .coordinateSpace(name: PlanningLaterRowPosition.coordinateSpace)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollPosition($position)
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

struct PlanningLaterDisclosure<Rows: View>: View {
    @Environment(\.locale) private var locale

    let count: Int
    @Binding var isExpanded: Bool
    let isHighlighted: Bool
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 8, content: rows)
                .padding(.top, 4)
        } label: {
            PlanningDisclosureLabel(
                title: Text(verbatim: PlanningFormatting.laterSectionTitle(count: count, locale: locale)),
                highlightLabel: isHighlighted
                    ? Text("Later · \(count), recently updated", bundle: .module)
                    : nil
            )
        }
        .planningDisclosureStyle()
        .id(PlanningScrollTarget.later)
    }
}

extension View {
    func planningDisclosureStyle() -> some View {
        #if os(iOS)
        disclosureGroupStyle(PlanningDisclosureStyle())
        #else
        tint(.secondary)
        #endif
    }
}

#if os(iOS)
private struct PlanningDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation { configuration.isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    configuration.label
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.trailing, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded
                ? Text("Expanded", bundle: .module)
                : Text("Collapsed", bundle: .module))

            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}
#endif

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
