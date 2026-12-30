import CoreGraphics
import Foundation
import YishiCore

/// The iPhone radar on its way from one line (0) to open (1). Every place and size follows from the progress, so a
/// tap, a finger and a spring all show the same picture. A pull past an end gives a progress outside of 0 and 1.
struct PlanningRadarOpening {
    struct Card {
        let width: CGFloat
        let lineHeight: CGFloat
        /// Where the time axis lies between the words of the closed line.
        let lineTrack: ClosedRange<CGFloat>
    }

    struct Tiles: Equatable {
        static let open = Tiles(inset: 2, sideGap: 3, rowGap: 3, outerRadius: 11, innerRadius: 11)

        let inset: CGFloat
        /// From the guard line to the tiles on each side of it.
        let sideGap: CGFloat
        /// From the importance axis to the tiles on each side of it.
        let rowGap: CGFloat
        /// The corners at the ends of the line, and the corners that appear when it parts.
        let outerRadius: CGFloat
        let innerRadius: CGFloat
    }

    static let linePadding: CGFloat = 9
    static let plotPadding: CGFloat = 11
    static let plotHeight: CGFloat = 176
    /// The shortest card still holds its words when it is pushed past the closed end.
    private static let minimumProgress = -0.06

    let progress: Double

    static func lineHeight(scale: CGFloat) -> CGFloat { trackHeight(scale: scale) + 2 * linePadding }
    static func trackHeight(scale: CGFloat) -> CGFloat { 30 * scale }
    static func plotTop(lineHeight: CGFloat) -> CGFloat { lineHeight - 3 }

    /// How far the card grows, which is also how far a finger moves it.
    static func travel(lineHeight: CGFloat) -> CGFloat {
        plotTop(lineHeight: lineHeight) + plotHeight + plotPadding - lineHeight
    }

    /// Past the ends the card resists the finger.
    static func following(_ progress: Double) -> Double {
        if progress > 1 { return 1 + (progress - 1) * 0.18 }
        return progress < 0 ? progress * 0.12 : progress
    }

    /// Where the card goes when the finger leaves it. The velocity counts whole ways per second.
    func opens(velocity: Double) -> Bool {
        abs(velocity) > 1.2 ? velocity > 0 : progress > 0.5
    }

    // MARK: - What shows when

    var fraction: Double { min(1, max(0, progress)) }
    /// The numbers of the line give way to their dots at the very start.
    var ringOpacity: Double { 1 - part(0, 0.22) }
    /// The words of the open radar come last.
    var labelOpacity: Double { part(0.55, 1) }
    var calloutOpacity: Double { part(0.9, 1) }
    /// The words make room for their numbers before the numbers show.
    var countWidth: Double { part(0.55, 0.85) }
    var countOpacity: Double { part(0.85, 1) }

    private func part(_ start: Double, _ end: Double) -> Double {
        min(1, max(0, (fraction - start) / (end - start)))
    }

    func between<Value: BinaryFloatingPoint>(_ line: Value, _ open: Value) -> Value {
        line + (open - line) * Value(fraction)
    }

    // MARK: - Where things are

    func cardHeight(lineHeight: CGFloat) -> CGFloat {
        lineHeight + Self.travel(lineHeight: lineHeight) * max(Self.minimumProgress, progress)
    }

    /// The time axis moves down out of the row of words first, and then takes the width of the card.
    func plot(in card: Card) -> CGRect {
        let down = part(0, 0.5)
        let wide = part(0.35, 1)
        let openTop = Self.plotTop(lineHeight: card.lineHeight)
        let left = card.lineTrack.lowerBound + (Self.plotPadding - card.lineTrack.lowerBound) * wide
        let right = card.lineTrack.upperBound + (card.width - Self.plotPadding - card.lineTrack.upperBound) * wide
        let top = Self.linePadding + (openTop - Self.linePadding) * down
        let lineBottom = card.lineHeight - Self.linePadding
        let bottom = lineBottom + (openTop + Self.plotHeight - lineBottom) * max(Self.minimumProgress, progress)
        return CGRect(x: left, y: top, width: max(0, right - left), height: bottom - top)
    }

    func tiles(lineHeight: CGFloat) -> Tiles {
        let open = Tiles.open
        return Tiles(
            inset: between(0, open.inset),
            sideGap: between(1, open.sideGap),
            rowGap: between(0, open.rowGap),
            outerRadius: between((lineHeight - 2 * Self.linePadding) / 2, open.outerRadius),
            innerRadius: between(0, open.innerRadius)
        )
    }

    /// The center of a task in the plot. The tasks of one number start together at its place.
    func dot(
        _ evaluation: PlannedTaskEvaluation, importance: Double, in group: PlanningRadarLineGroup, size: CGSize
    ) -> CGPoint {
        let start = number(group, size: size)
        let end = Self.openDot(evaluation, importance: importance, size: size)
        return CGPoint(x: start.x + (end.x - start.x) * part(0, 0.6), y: between(start.y, end.y))
    }

    func number(_ group: PlanningRadarLineGroup, size: CGSize) -> CGPoint {
        let x = PlanningEngine.projectedX(
            for: group.radarX, width: size.width, paddingX: size.width * PlanningEngine.radarHorizontalPaddingRatio
        )
        return CGPoint(x: x, y: size.height / 2)
    }

    static func openDot(_ evaluation: PlannedTaskEvaluation, importance: Double, size: CGSize) -> CGPoint {
        CGPoint(
            x: PlanningEngine.projectedX(
                for: evaluation.radarX, width: size.width,
                paddingX: size.width * PlanningEngine.radarHorizontalPaddingRatio
            ),
            y: PlanningEngine.projectedY(
                for: 1 - importance, height: size.height, paddingY: size.height * PlanningEngine.radarVerticalPaddingRatio
            )
        )
    }
}

/// Tasks whose dots would lie on top of each other on the one-line radar.
struct PlanningRadarLineGroup: Identifiable {
    /// In list order, so the first one leads.
    let evaluations: [PlannedTaskEvaluation]
    /// The middle of its tasks on the time axis.
    let radarX: Double
    var id: UUID? { evaluations.first?.id }

    private struct Dot {
        let evaluation: PlannedTaskEvaluation
        let rank: Int
        let x: Double
    }

    static func groups(_ evaluations: [PlannedTaskEvaluation], width: Double, spacing: Double) -> [Self] {
        let padding = width * PlanningEngine.radarHorizontalPaddingRatio
        let dots = evaluations.enumerated().map { rank, evaluation in
            let x = PlanningEngine.projectedX(for: evaluation.radarX, width: width, paddingX: padding)
            return Dot(evaluation: evaluation, rank: rank, x: x)
        }.sorted { ($0.x, $0.rank) < ($1.x, $1.rank) }
        var clusters: [[Dot]] = []
        for dot in dots {
            // An urgent task never shares a dot with one that has time to spare.
            if let last = clusters.last?.last, dot.x - last.x < spacing, dot.evaluation.isUrgent == last.evaluation.isUrgent {
                clusters[clusters.count - 1].append(dot)
            } else {
                clusters.append([dot])
            }
        }
        return clusters.map { cluster in
            Self(
                evaluations: cluster.sorted { $0.rank < $1.rank }.map(\.evaluation),
                radarX: cluster.reduce(0) { $0 + $1.evaluation.radarX } / Double(cluster.count)
            )
        }
    }
}
