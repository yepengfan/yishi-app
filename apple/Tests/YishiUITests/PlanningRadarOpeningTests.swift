import CoreGraphics
import Foundation
import Testing
import YishiCore
@testable import YishiUI

/// The iPhone radar between one line and open, at every hundredth of the way.
@MainActor
struct PlanningRadarOpeningTests {
    private let steps = (0...100).map { PlanningRadarOpening(progress: Double($0) / 100) }
    private let card = PlanningRadarOpening.Card(width: 361, lineHeight: 48, lineTrack: 50...290)

    @Test func startsAsTheLineAndEndsAsTheTiles() {
        let line = steps[0]
        #expect(line.cardHeight(lineHeight: 48) == 48)
        #expect(line.plot(in: card) == CGRect(x: 50, y: 9, width: 240, height: 30))
        #expect(line.tiles(lineHeight: 48) == PlanningRadarOpening.Tiles(
            inset: 0, sideGap: 1, rowGap: 0, outerRadius: 15, innerRadius: 0
        ))
        let open = steps[100]
        #expect(open.cardHeight(lineHeight: 48) == 232)
        #expect(open.plot(in: card) == CGRect(x: 11, y: 45, width: 339, height: 176))
        #expect(open.tiles(lineHeight: 48) == .open)
        #expect(line.ringOpacity == 1 && line.countWidth == 0 && line.labelOpacity == 0)
        #expect(open.ringOpacity == 0 && open.countWidth == 1 && open.countOpacity == 1 && open.labelOpacity == 1)
    }

    /// The widest words reach 10 points before the line, and 9 points below the middle of the row.
    @Test(arguments: [48, 56, 66]) func tilesNeverCoverTheWords(lineHeight: CGFloat) {
        let card = PlanningRadarOpening.Card(width: 343, lineHeight: lineHeight, lineTrack: 74...250)
        let wordsBottom = lineHeight / 2 + 12
        for opening in steps {
            let plot = opening.plot(in: card)
            #expect(plot.minX >= 64 && plot.maxX <= 260 || plot.minY > wordsBottom, "\(opening.progress)")
            #expect(plot.maxY <= opening.cardHeight(lineHeight: lineHeight) - 9)
        }
    }

    @Test func nothingJumps() throws {
        let groups = PlanningRadarLineGroup.groups(plan, width: 240, spacing: 18)
        #expect(groups.contains { $0.evaluations.count > 1 } && groups.contains { $0.evaluations.count == 1 })
        for group in groups {
            for task in group.evaluations {
                let places = steps.map { opening in
                    let plot = opening.plot(in: card)
                    let dot = opening.dot(task, importance: task.task.importanceScore, in: group, size: plot.size)
                    return CGPoint(x: plot.minX + dot.x, y: plot.minY + dot.y)
                }
                for (from, to) in zip(places, places.dropFirst()) {
                    #expect(hypot(to.x - from.x, to.y - from.y) < 4)
                }
            }
        }
        for (from, to) in zip(steps, steps.dropFirst()) {
            #expect(abs(to.ringOpacity - from.ringOpacity) < 0.05)
            #expect(abs(to.countWidth - from.countWidth) < 0.05)
            #expect(to.cardHeight(lineHeight: 48) > from.cardHeight(lineHeight: 48))
        }
    }

    @Test func pastTheEndsTheWordsStayInsideTheCard() {
        #expect(PlanningRadarOpening(progress: -1).cardHeight(lineHeight: 48) >= 36)
        #expect(PlanningRadarOpening(progress: 1.1).cardHeight(lineHeight: 48) > 232)
        #expect(PlanningRadarOpening(progress: 1.1).plot(in: card).height > 176)
        #expect(PlanningRadarOpening(progress: 1.1).labelOpacity == 1)
    }

    /// The word and its number are two texts, so that the number can come and go.
    @Test(arguments: ["en", "zh-Hans"]) func theCountFollowsTheWord(language: String) {
        let locale = Locale(identifier: language)
        for isUrgent in [true, false] {
            let word = PlanningFormatting.urgencyLabel(isUrgent: isUrgent, locale: locale)
            let count = plan.count { $0.isUrgent == isUrgent }
            #expect(PlanningFormatting.urgencyCount(plan, isUrgent: isUrgent, locale: locale) == "\(word) \(count)")
        }
    }

    private var plan: [PlannedTaskEvaluation] {
        let now = Date(timeIntervalSince1970: 1_765_171_200)
        let store = InMemoryFocusStore(initialSnapshot: FocusSeedData.makeInitialSnapshot(now: now))
        return PomodoroEngine(clock: ManualFocusClock(initialDate: now), store: store).rankedPlan(at: now)
    }
}
