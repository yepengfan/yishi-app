#if os(iOS)
import SwiftUI
import YishiCore

/// The radar above the list. On iPhone it starts as one line, and the device remembers whether it is open.
struct PlanningPhoneRadar: View {
    /// The progress on the screen, also in the middle of an animation, for a finger that takes the card over.
    fileprivate final class Shown {
        private(set) var progress = 0.0

        func opening(at progress: Double) -> PlanningRadarOpening {
            self.progress = progress
            return PlanningRadarOpening(progress: progress)
        }
    }

    private struct Grip {
        let progress: Double
        let translation: CGFloat
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var textScale = 1.0
    @AppStorage("planning.radarExpanded") private var isExpanded = false
    /// Where the card is or moves to, once it has moved. A change of the stored value alone does not animate after a tap.
    @State private var position: Double?
    @State private var grip: Grip?
    @GestureState private var isDragging = false
    @State private var shown = Shown()

    let plot: PlanningRadarPlot

    /// Dots grow with the text up to the size at which a number still fits the line.
    private var scale: CGFloat { min(textScale, 1.6) }
    private var lineHeight: CGFloat { PlanningRadarOpening.lineHeight(scale: scale) }

    var body: some View {
        if UIDevice.current.userInterfaceIdiom != .phone {
            PlanningRadarView(plot: plot)
        } else if dynamicTypeSize.isAccessibilitySize {
            PlanningScrollingPhoneRadar(plot: plot, scale: scale, isExpanded: isExpanded, onToggle: toggle)
        } else {
            PlanningRadarPicture(
                progress: position ?? (isExpanded ? 1 : 0), plot: plot, scale: scale, isExpanded: isExpanded,
                shown: shown, drag: drag, onToggle: toggle
            )
            .onChange(of: isDragging) { _, isDragging in
                // A drag that the system takes away ends without a call of `onEnded`.
                if !isDragging { settle(velocity: 0) }
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                // While another app comes to the front, the system reports the finger at a false place.
                guard scenePhase == .active else { return }
                if grip == nil {
                    guard abs(value.translation.height) >= abs(value.translation.width) else { return }
                    grip = Grip(progress: shown.progress, translation: value.translation.height)
                    plot.actions.onDismissCallout()
                }
                guard let grip else { return }
                let way = (value.translation.height - grip.translation) / PlanningRadarOpening.travel(lineHeight: lineHeight)
                var transaction = Transaction()
                // The spring after the drag starts with the speed of the finger.
                transaction.tracksVelocity = true
                withTransaction(transaction) {
                    position = PlanningRadarOpening.following(grip.progress + way)
                }
            }
            .onEnded { value in
                settle(velocity: value.velocity.height / PlanningRadarOpening.travel(lineHeight: lineHeight))
            }
    }

    private func settle(velocity: Double) {
        guard grip != nil else { return }
        grip = nil
        move(open: PlanningRadarOpening(progress: position ?? shown.progress).opens(velocity: velocity))
    }

    private func toggle() {
        if isExpanded { plot.actions.onDismissCallout() }
        move(open: !isExpanded)
    }

    private func move(open: Bool) {
        withAnimation(reduceMotion ? nil : .spring(Spring(mass: 1, stiffness: 320, damping: 32))) {
            position = open ? 1 : 0
            isExpanded = open
        }
    }
}

/// The card at one moment between the line and the open radar.
private struct PlanningRadarPicture<Drag: Gesture>: View, Animatable {
    var progress: Double
    let plot: PlanningRadarPlot
    let scale: CGFloat
    let isExpanded: Bool
    let shown: PlanningPhoneRadar.Shown
    let drag: Drag
    let onToggle: () -> Void

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let opening = shown.opening(at: progress)
        let lineHeight = PlanningRadarOpening.lineHeight(scale: scale)
        let height = opening.cardHeight(lineHeight: lineHeight)
        // The whole line opens the radar, and only the row of words closes it.
        let switchHeight = isExpanded ? PlanningRadarOpening.plotTop(lineHeight: lineHeight) : height
        PlanningRadarSwitch(
            evaluations: plot.evaluations, opening: opening, isExpanded: isExpanded, rowHeight: lineHeight,
            height: switchHeight,
            corners: RectangleCornerRadii(
                topLeading: 22, bottomLeading: isExpanded ? 0 : 22, bottomTrailing: isExpanded ? 0 : 22, topTrailing: 22
            ),
            onToggle: onToggle
        )
        .highPriorityGesture(drag)
        .frame(height: height, alignment: .top)
        .backgroundPreferenceValue(PlanningRadarSwitch.TrackEdges.self) { edges in
            GeometryReader { proxy in
                if let track = edges.track(in: proxy) {
                    let card = PlanningRadarOpening.Card(width: proxy.size.width, lineHeight: lineHeight, lineTrack: track)
                    let frame = opening.plot(in: card)
                    plot(opening, trackWidth: track.upperBound - track.lowerBound)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
        .background(YishiPalette.cardSurface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(YishiPalette.hairline, lineWidth: 1)
        }
        .gesture(drag)
    }

    private func plot(_ opening: PlanningRadarOpening, trackWidth: CGFloat) -> PlanningRadarPlot {
        var plot = plot
        plot.opening = opening
        plot.line = PlanningRadarPlot.Line(
            groups: PlanningRadarLineGroup.groups(plot.evaluations, width: trackWidth, spacing: 18 * scale), scale: scale
        )
        plot.takesInput = isExpanded
        return plot
    }
}

/// The radar at accessibility text sizes, where it scrolls with the list. The words have a row of their own there.
private struct PlanningScrollingPhoneRadar: View {
    let plot: PlanningRadarPlot
    let scale: CGFloat
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            PlanningRadarSwitch(
                evaluations: plot.evaluations, opening: PlanningRadarOpening(progress: isExpanded ? 1 : 0),
                isExpanded: isExpanded, onToggle: onToggle
            )
            if isExpanded {
                plot.padding(.horizontal, 11)
            } else {
                Button(action: onToggle) {
                    GeometryReader { proxy in line(width: proxy.size.width) }
                        .frame(height: PlanningRadarOpening.trackHeight(scale: scale))
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .padding(.leading, 14)
                .padding(.trailing, 10)
            }
        }
        .padding(.top, 9)
        .padding(.bottom, isExpanded ? 11 : 9)
        .background(YishiPalette.cardSurface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(YishiPalette.hairline, lineWidth: 1)
        }
    }

    private func line(width: CGFloat) -> PlanningRadarPlot {
        var plot = plot
        plot.opening = PlanningRadarOpening(progress: 0)
        plot.line = PlanningRadarPlot.Line(
            groups: PlanningRadarLineGroup.groups(plot.evaluations, width: width, spacing: 18 * scale), scale: scale
        )
        plot.takesInput = false
        return plot
    }
}

/// The row with both words and the chevron. It opens and closes the radar at the same place.
private struct PlanningRadarSwitch: View {
    /// The parts of the row that the time axis of the line lies between.
    struct TrackEdges: PreferenceKey {
        enum Part { case urgent, onTrack, chevron }

        static let defaultValue: [Part: Anchor<CGRect>] = [:]

        static func reduce(value: inout [Part: Anchor<CGRect>], nextValue: () -> [Part: Anchor<CGRect>]) {
            value.merge(nextValue()) { $1 }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let evaluations: [PlannedTaskEvaluation]
    let opening: PlanningRadarOpening
    let isExpanded: Bool
    /// The words stay in the middle of this height when the press area is taller.
    var rowHeight: CGFloat?
    var height: CGFloat?
    /// The press area and the frame of the keyboard focus follow the card.
    var corners = RectangleCornerRadii()
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            words
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(height: rowHeight)
                .frame(height: height, alignment: .top)
                .contentShape(.rect(cornerRadii: corners, style: .continuous))
                // The words follow the card, not the animation of the button when the finger leaves it.
                .transaction { $0.animation = nil }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(PlanningFormatting.radarLineSummary(evaluations))
        .accessibilityValue(isExpanded ? Text("Expanded", bundle: .module) : Text("Collapsed", bundle: .module))
        .accessibilityHint(isExpanded ? Text("Collapse Radar", bundle: .module) : Text("Show Radar", bundle: .module))
        .accessibilityIdentifier("planning-radar-switch")
        .accessibilityAction(.default, onToggle)
        .accessibilitySortPriority(1)
    }

    @ViewBuilder
    private var words: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                row
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        side(isUrgent: true)
                        Spacer(minLength: 8)
                        chevron
                    }
                    side(isUrgent: false)
                }
            }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 0) {
            side(isUrgent: true)
            Spacer(minLength: 8)
            side(isUrgent: false)
            chevron
        }
    }

    private func side(isUrgent: Bool) -> some View {
        HStack(spacing: 0) {
            Text(PlanningFormatting.urgencyLabel(isUrgent: isUrgent))
                .anchorPreference(key: TrackEdges.self, value: .bounds) { [isUrgent ? .urgent : .onTrack: $0] }
            RevealedWidth(fraction: opening.countWidth) {
                Text(verbatim: " \(evaluations.count { $0.isUrgent == isUrgent })")
                    .monospacedDigit()
                    .opacity(opening.countOpacity)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(isUrgent ? YishiPalette.quadrantQ1Accent : YishiPalette.quadrantQ2Accent)
        .lineLimit(1)
        .fixedSize()
    }

    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .rotationEffect(.degrees(180 * opening.fraction))
            .anchorPreference(key: TrackEdges.self, value: .bounds) { [.chevron: $0] }
            .padding(.leading, 10)
    }
}

private extension [PlanningRadarSwitch.TrackEdges.Part: Anchor<CGRect>] {
    /// The place of the line, also while the numbers of the open radar move the words.
    func track(in proxy: GeometryProxy) -> ClosedRange<CGFloat>? {
        guard let urgent = self[.urgent], let onTrack = self[.onTrack], let chevron = self[.chevron] else { return nil }
        let start = proxy[urgent].maxX + 10
        let end = proxy[chevron].minX - 10 - proxy[onTrack].width - 10
        return start...Swift.max(start, end)
    }
}

/// Gives its content only a part of its width, so that the words next to it move aside step by step.
private struct RevealedWidth: Layout {
    let fraction: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: size.width * fraction, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .unspecified)
    }
}
#endif
