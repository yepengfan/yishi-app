import Foundation
import Testing
@testable import YishiCore

@Suite("RollingFocusWindow")
struct RollingFocusWindowTests {
    private let now = Date(timeIntervalSince1970: 1_765_171_200)
    private let taskID = UUID()

    private func makeSession(
        startOffsetHours: Double,
        durationMinutes: Double,
        outcome: SessionOutcome = .completed,
        title: String = "Task"
    ) -> FocusSession {
        let start = now.addingTimeInterval(startOffsetHours * 3600)
        let duration = durationMinutes * 60
        return FocusSession(
            taskID: taskID,
            taskTitle: title,
            startedAt: start,
            endedAt: start.addingTimeInterval(duration),
            plannedSeconds: 25 * 60,
            actualSeconds: duration,
            outcome: outcome
        )
    }

    @Test("Excludes sessions completely before the 6-hour window")
    func excludesBeforeWindow() {
        let oldSession = makeSession(startOffsetHours: -7.0, durationMinutes: 25)
        let edgeEnded = makeSession(startOffsetHours: -6.5, durationMinutes: 30) // ends exactly at -6h

        let segments = RollingFocusWindow.segments(
            from: [oldSession, edgeEnded],
            activeSession: nil,
            endingAt: now
        )

        #expect(segments.isEmpty)
    }

    @Test("Clips session straddling the left boundary while preserving original timestamps")
    func clipsLeftBoundary() {
        let straddling = makeSession(startOffsetHours: -6.25, durationMinutes: 30, title: "Straddle")
        let windowStart = now.addingTimeInterval(-6 * 3600)

        let segments = RollingFocusWindow.segments(
            from: [straddling],
            activeSession: nil,
            endingAt: now
        )

        #expect(segments.count == 1)
        let seg = segments[0]
        #expect(seg.clippedStart == windowStart)
        #expect(seg.clippedEnd == straddling.endedAt)
        #expect(seg.originalStart == straddling.startedAt)
        #expect(seg.originalEnd == straddling.endedAt)
        #expect(seg.kind == .completed)
    }

    @Test("Preserves completed and interrupted sessions inside window in chronological order")
    func preservesInsideWindow() {
        let later = makeSession(startOffsetHours: -1.0, durationMinutes: 25, outcome: .completed, title: "Second")
        let earlier = makeSession(startOffsetHours: -3.5, durationMinutes: 12, outcome: .interrupted, title: "First")

        let segments = RollingFocusWindow.segments(
            from: [later, earlier],
            activeSession: nil,
            endingAt: now
        )

        #expect(segments.count == 2)
        #expect(segments[0].taskTitle == "First")
        #expect(segments[0].kind == .interrupted)
        #expect(segments[1].taskTitle == "Second")
        #expect(segments[1].kind == .completed)
    }

    @Test("Fuses active live session against now at the right edge")
    func includesActiveLiveSession() {
        let activeStart = now.addingTimeInterval(-18 * 60)
        let active = ActiveSessionContext(
            taskID: taskID,
            taskTitle: "Live Focus",
            startedAt: activeStart,
            plannedSeconds: 25 * 60,
            accumulatedActiveSeconds: 0,
            lastResumedAt: activeStart
        )

        let segments = RollingFocusWindow.segments(
            from: [],
            activeSession: active,
            endingAt: now
        )

        #expect(segments.count == 1)
        let seg = segments[0]
        #expect(seg.kind == .active)
        #expect(seg.isLive)
        #expect(seg.clippedStart == activeStart)
        #expect(seg.clippedEnd == now)
        #expect(seg.actualSeconds == 18 * 60)
    }

    @Test("Hit-testing resolves exact taps, nearby taps within tolerance, and misses outside tolerance")
    func segmentHitTesting() {
        let session = makeSession(startOffsetHours: -2.0, durationMinutes: 25, title: "Target")
        let segments = RollingFocusWindow.segments(
            from: [session],
            activeSession: nil,
            endingAt: now
        )

        // Exact hit inside the session
        let exactDate = session.startedAt.addingTimeInterval(10 * 60)
        #expect(RollingFocusWindow.segment(at: exactDate, in: segments)?.taskTitle == "Target")

        // Tap 2 minutes before start (within default 3m tolerance)
        let nearDate = session.startedAt.addingTimeInterval(-120)
        #expect(RollingFocusWindow.segment(at: nearDate, in: segments)?.taskTitle == "Target")

        // Tap 10 minutes before start (outside tolerance)
        let farDate = session.startedAt.addingTimeInterval(-600)
        #expect(RollingFocusWindow.segment(at: farDate, in: segments) == nil)
    }
}
