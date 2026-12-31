import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite("BudgetedQueueEngine & Persistence")
struct BudgetedQueueTests {
    private static func makeUTCDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) -> (date: Date, calendar: Calendar) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        // Intentionally use Sunday firstWeekday to prove Monday 00:00 bounds do not depend on locale firstWeekday.
        calendar.firstWeekday = 1
        let components = DateComponents(
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )
        let date = calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
        return (date, calendar)
    }

    @Test("BudgetCadence converts daily to weekly equivalent and computes Monday 00:00 weekly bounds")
    func cadenceWeeklyEquivalentAndPeriodBounds() {
        let daily = BudgetCadence.daily(targetMinutes: 25)
        let weekly = BudgetCadence.weekly(targetMinutes: 180)
        #expect(daily.weeklyEquivalentMinutes == 175)
        #expect(weekly.weeklyEquivalentMinutes == 180)
        #expect(daily.isDaily)
        #expect(!weekly.isDaily)

        // 2026-12-13 is a Sunday; its Monday week start must be 2026-12-07 00:00 UTC.
        let (sunday, calendar) = Self.makeUTCDate(year: 2026, month: 12, day: 13, hour: 15, minute: 30)
        let (expectedMonday, _) = Self.makeUTCDate(year: 2026, month: 12, day: 7, hour: 0, minute: 0)
        let (expectedNextMonday, _) = Self.makeUTCDate(year: 2026, month: 12, day: 14, hour: 0, minute: 0)
        let (expectedSundayStart, _) = Self.makeUTCDate(year: 2026, month: 12, day: 13, hour: 0, minute: 0)

        let weekInterval = weekly.periodBounds(for: sunday, calendar: calendar)
        #expect(weekInterval.start == expectedMonday)
        #expect(weekInterval.end == expectedNextMonday)

        let dayInterval = daily.periodBounds(for: sunday, calendar: calendar)
        #expect(dayInterval.start == expectedSundayStart)
        #expect(dayInterval.end == expectedNextMonday)
    }

    @Test("Cadence toggle conversion preserves sensible weekly/daily equivalents")
    func cadenceConversionHelpers() {
        let weekly = BudgetCadence.weekly(targetMinutes: 180)
        let asDaily = weekly.converted(toDaily: true)
        #expect(asDaily == .daily(targetMinutes: 25))

        let daily = BudgetCadence.daily(targetMinutes: 30)
        let asWeekly = daily.converted(toDaily: false)
        #expect(asWeekly == .weekly(targetMinutes: 210))
    }

    @Test("Index letter derivation supports Chinese Pinyin initials, English initials, and # fallback")
    func contactsSectionIndexGrouping() {
        #expect(BudgetedQueueEngine.indexLetter(for: "播客精听") == "B")
        #expect(BudgetedQueueEngine.indexLetter(for: "读书") == "D")
        #expect(BudgetedQueueEngine.indexLetter(for: "钢琴练习") == "G")
        #expect(BudgetedQueueEngine.indexLetter(for: "健身训练") == "J")
        #expect(BudgetedQueueEngine.indexLetter(for: "课程学习") == "K")
        #expect(BudgetedQueueEngine.indexLetter(for: "论文精读") == "L")
        #expect(BudgetedQueueEngine.indexLetter(for: "写作沉淀") == "X")
        #expect(BudgetedQueueEngine.indexLetter(for: "英语精听") == "Y")
        #expect(BudgetedQueueEngine.indexLetter(for: "reading") == "R")
        #expect(BudgetedQueueEngine.indexLetter(for: "100 Days") == "#")
        #expect(BudgetedQueueEngine.indexLetter(for: "   ") == "#")
    }

    @Test("Daily queue resets today spent across midnight while retaining weekly total in same week")
    func dailyResetAndWeeklyRollup() {
        let (wednesdayMorning, calendar) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 9, minute: 0)
        let (tuesdayEvening, _) = Self.makeUTCDate(year: 2026, month: 12, day: 8, hour: 20, minute: 0)
        let (priorSunday, _) = Self.makeUTCDate(year: 2026, month: 12, day: 6, hour: 18, minute: 0)

        let itemID = UUID()
        let queue = BudgetedQueue(
            name: "英语精听",
            cadence: .daily(targetMinutes: 30),
            accent: .sage,
            items: [QueueItem(id: itemID, title: "Economist", spentSeconds: 50 * 60, createdAt: priorSunday)],
            createdAt: priorSunday
        )
        let sessions = [
            FocusSession(
                taskID: itemID,
                taskTitle: "Economist",
                startedAt: priorSunday.addingTimeInterval(-20 * 60),
                endedAt: priorSunday,
                plannedSeconds: 20 * 60,
                actualSeconds: 20 * 60,
                outcome: .completed,
                queueID: queue.id,
                queueItemID: itemID
            ),
            FocusSession(
                taskID: itemID,
                taskTitle: "Economist",
                startedAt: tuesdayEvening.addingTimeInterval(-30 * 60),
                endedAt: tuesdayEvening,
                plannedSeconds: 30 * 60,
                actualSeconds: 30 * 60,
                outcome: .completed,
                queueID: queue.id,
                queueItemID: itemID
            )
        ]

        let evaluation = BudgetedQueueEngine.evaluate(
            queue: queue,
            sessions: sessions,
            now: wednesdayMorning,
            calendar: calendar
        )
        #expect(evaluation.cycleSpentMinutes == 0)
        #expect(evaluation.remainingCycleMinutes == 30)
        #expect(!evaluation.isBudgetMet)
        #expect(evaluation.weeklySpentMinutes == 30)
        #expect(evaluation.weeklyTargetMinutes == 210)
    }

    @Test("Pomodoro session on queue head accumulates spentSeconds and budget without completing item")
    func pomodoroDeductsQueueBudgetWithoutCompletingItem() {
        let (start, _) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 10, minute: 0)
        let clock = ManualFocusClock(initialDate: start)
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(
            clock: clock, store: store, settings: FocusSettings(endBehavior: .keepCounting)
        )

        let queue = engine.addQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            accent: .terracotta,
            firstItemTitle: "精读 DDIA"
        )
        #expect(queue != nil)
        guard let queue else { return }

        engine.launchFocus(onQueueID: queue.id)
        #expect(engine.phase == .focusing)
        #expect(engine.activeSession?.queueID == queue.id)
        #expect(engine.activeSession?.queueItemID == queue.headItem?.id)

        clock.advance(by: 25 * 60)
        engine.tick()
        #expect(engine.phase == .overrun)

        let recorded = engine.logAndStartBreak()
        #expect(recorded?.queueID == queue.id)
        #expect(recorded?.queueItemID == queue.headItem?.id)

        let updatedQueue = engine.queues.first(where: { $0.id == queue.id })
        #expect(updatedQueue?.headItem?.title == "精读 DDIA")
        #expect(updatedQueue?.headItem?.isCompleted == false)
        #expect(updatedQueue?.headItem?.roundedSpentMinutes == 25)

        let eval = engine.queueEvaluations().first(where: { $0.queue.id == queue.id })
        #expect(eval?.cycleSpentMinutes == 25)
        #expect(eval?.remainingCycleMinutes == 155)
        #expect(eval?.isBudgetMet == false)
    }

    @Test("Manual head completion advances queue, sets 3.5s undo notice, and undo restores exact head order")
    func manualHeadCompletionAndUndo() {
        let (start, _) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 10, minute: 0)
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())

        guard let queue = engine.addQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            firstItemTitle: "第一本书"
        ) else {
            Issue.record("Failed to create queue")
            return
        }
        _ = engine.appendQueueItem(to: queue.id, title: "第二本书")
        _ = engine.appendQueueItem(to: queue.id, title: "第三本书")

        let completed = engine.completeQueueHeadItem(in: queue.id)
        #expect(completed?.title == "第一本书")
        #expect(engine.queues.first?.headItem?.title == "第二本书")
        #expect(engine.activeQueueItemUndo()?.itemTitle == "第一本书")

        // Still valid before 3.5s
        clock.advance(by: 3.0)
        #expect(engine.activeQueueItemUndo()?.itemTitle == "第一本书")

        // Undo restores exact head position
        let restored = engine.undoPendingQueueItemCompletion()
        #expect(restored?.title == "第一本书")
        #expect(engine.queues.first?.openItems.map(\.title) == ["第一本书", "第二本书", "第三本书"])
        #expect(engine.pendingQueueItemUndo == nil)

        // Complete again and let undo expire after 3.5s wall-clock
        _ = engine.completeQueueHeadItem(in: queue.id)
        clock.advance(by: 3.6)
        #expect(engine.activeQueueItemUndo() == nil)
    }

    @Test("Soft planning candidates prioritize daily unmet, highest weekly ratio, max 2, respecting free time")
    func softPlanningCandidatePriorityAndFreeTime() {
        let (now, calendar) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 14, minute: 0)
        let dailyMet = BudgetedQueue(
            name: "钢琴练习",
            cadence: .daily(targetMinutes: 20),
            items: [QueueItem(title: "肖邦夜曲", createdAt: now)],
            createdAt: now.addingTimeInterval(-400)
        )
        let dailyUnmet = BudgetedQueue(
            name: "英语精听",
            cadence: .daily(targetMinutes: 30),
            items: [QueueItem(title: "Economist", createdAt: now)],
            createdAt: now.addingTimeInterval(-300)
        )
        let weeklyHighRatio = BudgetedQueue(
            name: "论文精读",
            cadence: .weekly(targetMinutes: 120),
            items: [QueueItem(title: "Spanner", createdAt: now)],
            createdAt: now.addingTimeInterval(-200)
        )
        let weeklyLowRatio = BudgetedQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            items: [QueueItem(title: "DDIA", createdAt: now)],
            createdAt: now.addingTimeInterval(-100)
        )
        let emptyQueue = BudgetedQueue(
            name: "空队列",
            cadence: .daily(targetMinutes: 20),
            items: [],
            createdAt: now
        )
        let sessions = Self.makeCandidateFixtureSessions(
            dailyMet: dailyMet,
            weeklyLowRatio: weeklyLowRatio,
            now: now
        )

        let evaluations = BudgetedQueueEngine.evaluateAll(
            queues: [dailyMet, dailyUnmet, weeklyHighRatio, weeklyLowRatio, emptyQueue],
            sessions: sessions,
            now: now,
            calendar: calendar
        )

        let unknownCalendarCandidates = BudgetedQueueEngine.planningCandidates(
            from: evaluations,
            todayFreeMinutes: nil,
            maxCount: 2
        )
        #expect(unknownCalendarCandidates.map(\.queue.name) == ["英语精听", "论文精读"])

        let busyDayCandidates = BudgetedQueueEngine.planningCandidates(
            from: evaluations,
            todayFreeMinutes: 10,
            maxCount: 2
        )
        #expect(busyDayCandidates.isEmpty)
    }

    private static func makeCandidateFixtureSessions(
        dailyMet: BudgetedQueue,
        weeklyLowRatio: BudgetedQueue,
        now: Date
    ) -> [FocusSession] {
        [
            FocusSession(
                taskID: dailyMet.items[0].id,
                taskTitle: "肖邦夜曲",
                startedAt: now.addingTimeInterval(-60 * 60),
                endedAt: now.addingTimeInterval(-40 * 60),
                plannedSeconds: 20 * 60,
                actualSeconds: 20 * 60,
                outcome: .completed,
                queueID: dailyMet.id,
                queueItemID: dailyMet.items[0].id
            ),
            FocusSession(
                taskID: weeklyLowRatio.items[0].id,
                taskTitle: "DDIA",
                startedAt: now.addingTimeInterval(-3 * 3600),
                endedAt: now.addingTimeInterval(-1 * 3600),
                plannedSeconds: 120 * 60,
                actualSeconds: 120 * 60,
                outcome: .completed,
                queueID: weeklyLowRatio.id,
                queueItemID: weeklyLowRatio.items[0].id
            )
        ]
    }

    @Test("Legacy FocusStoreSnapshot JSON without queues or queue session fields decodes cleanly")
    func backwardCompatibleStoreDecoding() throws {
        let legacyJSON = """
        {
          "hiddenCalendarIDs": [],
          "selectedPresetMinutes": 25,
          "sessions": [
            {
              "actualSeconds": 1500,
              "endedAt": "2026-12-09T09:25:00Z",
              "id": "11111111-1111-1111-1111-111111111111",
              "outcome": "completed",
              "plannedSeconds": 1500,
              "startedAt": "2026-12-09T09:00:00Z",
              "taskID": "22222222-2222-2222-2222-222222222222",
              "taskTitle": "Legacy Task"
            }
          ],
          "tasks": [
            {
              "createdAt": "2026-12-09T08:00:00Z",
              "id": "22222222-2222-2222-2222-222222222222",
              "importanceScore": 0.72,
              "isCompleted": false,
              "title": "Legacy Task"
            }
          ]
        }
        """

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = Data(legacyJSON.utf8)
        let snapshot = try decoder.decode(FocusStoreSnapshot.self, from: data)
        #expect(snapshot.tasks.count == 1)
        #expect(snapshot.sessions.count == 1)
        #expect(snapshot.sessions[0].queueID == nil)
        #expect(snapshot.sessions[0].queueItemID == nil)
        #expect(snapshot.queues.isEmpty)
        #expect(snapshot.selectedQueueID == nil)
        #expect(snapshot.selectedQueueItemID == nil)
    }

    @Test("A new name and color leave the Live Activity and the clock of the running timer alone")
    func editingAQueueKeepsItsTimer() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 1_800_000_000))
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())
        let queue = try #require(engine.addQueue(
            name: "Reading", cadence: .weekly(targetMinutes: 60), accent: .sage, firstItemTitle: "Book"
        ))
        engine.launchFocus(onQueueID: queue.id)
        clock.advance(by: 600)
        let activity = try #require(engine.systemLiveActivitySnapshot())
        var expected = try #require(engine.activeSession)

        engine.updateQueue(queue.id, name: " Books ", accent: .slate)
        expected.queueName = "Books"
        #expect(engine.activeSession == expected)
        #expect(engine.systemLiveActivitySnapshot() == activity)
        engine.updateQueue(queue.id, name: "  ")
        #expect(engine.queues.first?.name == "Books")
        #expect(engine.queues.first?.accent == .slate)
        #expect(engine.activeSession == expected)
    }

    @Test("Default clean launch starts with zero mock queues while seed demo provides 8 queues")
    func cleanEmptyLaunchVersusSeedDemo() {
        let cleanEngine = PomodoroEngine(store: InMemoryFocusStore())
        #expect(cleanEngine.queues.isEmpty)
        #expect(cleanEngine.tasks.isEmpty)

        let (now, _) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 15, minute: 0)
        let seed = FocusSeedData.makeInitialSnapshot(now: now)
        #expect(seed.queues.count == 8)
        let evaluations = BudgetedQueueEngine.evaluateAll(queues: seed.queues, sessions: seed.sessions, now: now)
        #expect(evaluations.contains(where: { $0.isBudgetMet }))
        #expect(evaluations.contains(where: { !$0.isBudgetMet }))
        #expect(evaluations.contains(where: { $0.queue.cadence.isDaily }))
        #expect(evaluations.contains(where: { !$0.queue.cadence.isDaily }))
    }

    @Test("Reordering and deleting items in a queue updates headItem cleanly")
    func reorderAndDeleteQueueItems() {
        let engine = PomodoroEngine(store: InMemoryFocusStore())
        guard let queue = engine.addQueue(
            name: "论文精读",
            cadence: .weekly(targetMinutes: 120),
            firstItemTitle: "Paper A"
        ) else {
            Issue.record("Failed to create queue")
            return
        }
        let itemB = engine.appendQueueItem(to: queue.id, title: "Paper B")
        _ = engine.appendQueueItem(to: queue.id, title: "Paper C")
        #expect(itemB != nil)

        // Move Paper C (index 2) to index 0
        engine.moveOpenQueueItems(in: queue.id, fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(engine.queues.first?.openItems.map(\.title) == ["Paper C", "Paper A", "Paper B"])
        #expect(engine.queues.first?.headItem?.title == "Paper C")

        // Delete Paper C (head) -> head advances to Paper A
        if let headID = engine.queues.first?.headItem?.id {
            engine.deleteQueueItem(headID, in: queue.id)
        }
        #expect(engine.queues.first?.headItem?.title == "Paper A")
    }

    @Test("Deletion protects the timed item after moving another item ahead of it")
    func deletingWhileFocusingOnReorderedQueue() throws {
        let clock = ManualFocusClock(initialDate: Date(timeIntervalSince1970: 0))
        let store = InMemoryFocusStore()
        let engine = PomodoroEngine(clock: clock, store: store)
        let queue = try #require(engine.addQueue(
            name: "Reading", cadence: .weekly(targetMinutes: 120), firstItemTitle: "Book A"
        ))
        let active = try #require(queue.headItem)
        let pending = try #require(engine.appendQueueItem(to: queue.id, title: "Book B"))

        engine.launchFocus(onQueueID: queue.id)
        engine.moveOpenQueueItems(in: queue.id, fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(engine.queues.first?.headItem?.id == pending.id)

        engine.deleteQueueItem(active.id, in: queue.id)
        engine.deleteQueueItem(pending.id, in: queue.id)

        #expect(engine.activeSession?.queueItemID == active.id)
        #expect(engine.queues.first?.openItems.map(\.id) == [active.id])
        let reloaded = PomodoroEngine(clock: clock, store: store)
        #expect(reloaded.queues.first?.openItems.map(\.id) == [active.id])
    }
}

extension BudgetedQueueTests {
    @Test("Completing the actively focused queue item finishes session cleanly and advances Focus target")
    func completingActivelyFocusedQueueItemFinishesSession() {
        let (start, _) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 10, minute: 0)
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())

        guard let queue = engine.addQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            firstItemTitle: "Book A"
        ) else {
            Issue.record("Failed to create queue")
            return
        }
        let itemB = engine.appendQueueItem(to: queue.id, title: "Book B")
        #expect(itemB != nil)

        engine.launchFocus(onQueueID: queue.id)
        clock.advance(by: 12 * 60)

        let completed = engine.completeQueueHeadItem(in: queue.id)
        #expect(completed?.title == "Book A")
        #expect(completed?.roundedSpentMinutes == 12)
        #expect(engine.phase == .ready)
        #expect(engine.activeSession == nil)
        #expect(engine.selectedQueueID == queue.id)
        #expect(engine.selectedQueueItemID == itemB?.id)
        #expect(engine.currentFocusTarget?.title == "Book B")

        // Completing from Focus now completes Book B rather than silently failing on stale Book A
        _ = engine.completeFocusedTask()
        #expect(engine.queues.first?.headItem == nil)
        #expect(engine.selectedQueueID == nil)
        #expect(engine.selectedQueueItemID == nil)
    }

    @Test("Undoing queue head completion restores Focus selection for both multi-item and single-item queues")
    func undoRestoresFocusSelectionWithoutHijackingTasks() {
        let (start, _) = Self.makeUTCDate(year: 2026, month: 12, day: 9, hour: 10, minute: 0)
        let clock = ManualFocusClock(initialDate: start)
        let engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore())

        guard let multiQueue = engine.addQueue(
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            firstItemTitle: "Book A"
        ), let singleQueue = engine.addQueue(
            name: "论文精读",
            cadence: .weekly(targetMinutes: 120),
            firstItemTitle: "Only Paper"
        ) else {
            Issue.record("Failed to create queues")
            return
        }
        let bookA = multiQueue.headItem
        let bookB = engine.appendQueueItem(to: multiQueue.id, title: "Book B")

        // Multi-item selected queue: complete A -> advances to B -> undo -> re-selects A
        engine.selectQueueHead(queueID: multiQueue.id)
        _ = engine.completeQueueHeadItem(in: multiQueue.id)
        #expect(engine.selectedQueueItemID == bookB?.id)
        _ = engine.undoPendingQueueItemCompletion()
        #expect(engine.selectedQueueID == multiQueue.id)
        #expect(engine.selectedQueueItemID == bookA?.id)
        #expect(engine.currentFocusTarget?.title == "Book A")

        // Single-item selected queue: complete Only Paper -> clears selection -> undo -> re-selects Only Paper
        engine.selectQueueHead(queueID: singleQueue.id)
        _ = engine.completeQueueHeadItem(in: singleQueue.id)
        #expect(engine.selectedQueueID == nil)
        #expect(engine.selectedQueueItemID == nil)
        _ = engine.undoPendingQueueItemCompletion()
        #expect(engine.selectedQueueID == singleQueue.id)
        #expect(engine.selectedQueueItemID == singleQueue.headItem?.id)
        #expect(engine.currentFocusTarget?.title == "Only Paper")

        // Discrete task selected: completing + undoing an unselected queue must not hijack Focus
        guard let discreteTask = engine.addTask(title: "Ship PR", select: true) else {
            Issue.record("Failed to create discrete task")
            return
        }
        #expect(engine.selectedTaskID == discreteTask.id)
        #expect(engine.selectedQueueID == nil)
        _ = engine.completeQueueHeadItem(in: multiQueue.id)
        _ = engine.undoPendingQueueItemCompletion()
        #expect(engine.selectedQueueID == nil)
        #expect(engine.currentFocusTarget?.title == "Ship PR")
    }
}
