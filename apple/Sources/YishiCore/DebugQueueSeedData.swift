#if DEBUG
import Foundation

/// Debug-only budgeted queue fixtures for `--seed-demo` launches, previews, and tests.
/// Covers 8 distinct Contacts A-Z letters (B, D, G, J, K, L, X, Y) across daily/weekly and unmet/met states.
public enum DebugQueueSeedData {
    private static let podcastQueueID = UUID(uuidString: "a1000001-0000-0000-0000-000000000001") ?? UUID()
    public static let readingQueueID = UUID(uuidString: "a1000002-0000-0000-0000-000000000002") ?? UUID()
    private static let pianoQueueID = UUID(uuidString: "a1000003-0000-0000-0000-000000000003") ?? UUID()
    private static let fitnessQueueID = UUID(uuidString: "a1000004-0000-0000-0000-000000000004") ?? UUID()
    private static let courseQueueID = UUID(uuidString: "a1000005-0000-0000-0000-000000000005") ?? UUID()
    private static let paperQueueID = UUID(uuidString: "a1000006-0000-0000-0000-000000000006") ?? UUID()
    private static let writingQueueID = UUID(uuidString: "a1000007-0000-0000-0000-000000000007") ?? UUID()
    private static let englishQueueID = UUID(uuidString: "a1000008-0000-0000-0000-000000000008") ?? UUID()

    private static let podcastHeadID = UUID(uuidString: "b1000001-0000-0000-0000-000000000001") ?? UUID()
    private static let readingHeadID = UUID(uuidString: "b1000002-0000-0000-0000-000000000002") ?? UUID()
    private static let pianoHeadID = UUID(uuidString: "b1000003-0000-0000-0000-000000000003") ?? UUID()
    private static let fitnessHeadID = UUID(uuidString: "b1000004-0000-0000-0000-000000000004") ?? UUID()
    private static let courseHeadID = UUID(uuidString: "b1000005-0000-0000-0000-000000000005") ?? UUID()
    private static let paperHeadID = UUID(uuidString: "b1000006-0000-0000-0000-000000000006") ?? UUID()
    private static let writingHeadID = UUID(uuidString: "b1000007-0000-0000-0000-000000000007") ?? UUID()
    private static let englishHeadID = UUID(uuidString: "b1000008-0000-0000-0000-000000000008") ?? UUID()

    private struct SessionSpec {
        let id: String
        let queueID: UUID
        let itemID: UUID
        let title: String
        let endedAt: Date
        let minutes: Int
    }

    public static func makeSeedQueuesAndSessions(
        now: Date,
        calendar: Calendar = .current
    ) -> (queues: [BudgetedQueue], sessions: [FocusSession]) {
        let queues = makeFirstHalfQueues(now: now) + makeSecondHalfQueues(now: now)
        let sessions = makeQueueSessions(now: now, calendar: calendar)
        return (queues, sessions)
    }

    public static func seedOptionalBudgetProof(in snapshot: inout FocusStoreSnapshot, now: Date) {
        var podcasts = makePodcastQueue(now: now)
        var reading = makeReadingQueue(now: now)
        podcasts.items[0].spentSeconds = 0
        reading.items[0].spentSeconds = 40 * 60
        var piano = makePianoQueue(now: now, creationAgeHours: 130)
        piano.hasBudget = false
        piano.items[0].spentSeconds = 0
        snapshot.queues = [podcasts, reading, piano]
        snapshot.sessions = [makeSession(from: SessionSpec(
            id: "c1000003-0000-0000-0000-000000000003",
            queueID: reading.id,
            itemID: reading.items[0].id,
            title: reading.items[0].title,
            endedAt: now.addingTimeInterval(-3_600),
            minutes: 40
        ))]
    }

    private static func makeFirstHalfQueues(now: Date) -> [BudgetedQueue] {
        [makePodcastQueue(now: now), makeReadingQueue(now: now), makePianoQueue(now: now), makeFitnessQueue(now: now)]
    }

    private static func makePodcastQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: podcastQueueID,
            name: String(localized: "Audio Podcasts", bundle: .module),
            cadence: .daily(targetMinutes: 25),
            accent: .slate,
            items: [
                QueueItem(
                    id: podcastHeadID,
                    title: String(localized: "Notes on Lex Fridman #442", bundle: .module),
                    spentSeconds: 50 * 60,
                    createdAt: now.addingTimeInterval(-96 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Huberman Lab: Sleep and Circadian Rhythms", bundle: .module),
                    createdAt: now.addingTimeInterval(-72 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Acquired: NVIDIA Deep Dive, Part 1", bundle: .module),
                    createdAt: now.addingTimeInterval(-48 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-120 * 3600)
        )
    }

    private static func makeReadingQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: readingQueueID,
            name: String(localized: "Reading", bundle: .module),
            cadence: .weekly(targetMinutes: 180),
            accent: .terracotta,
            items: [
                QueueItem(
                    id: readingHeadID,
                    title: String(localized: "Designing Data-Intensive Applications, Chapter 7", bundle: .module),
                    spentSeconds: 75 * 60,
                    createdAt: now.addingTimeInterval(-110 * 3600)
                ),
                QueueItem(
                    id: UUID(uuidString: "b1000021-0000-0000-0000-000000000021") ?? UUID(),
                    title: String(localized: "The Design of Everyday Things, Chapter 4", bundle: .module),
                    createdAt: now.addingTimeInterval(-90 * 3600)
                ),
                QueueItem(
                    id: UUID(uuidString: "b1000022-0000-0000-0000-000000000022") ?? UUID(),
                    title: String(localized: "Staff Engineer career path examples", bundle: .module),
                    createdAt: now.addingTimeInterval(-60 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Thinking, Fast and Slow, Part 2", bundle: .module),
                    createdAt: now.addingTimeInterval(-36 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Review Digital Minimalism", bundle: .module),
                    spentSeconds: 140 * 60,
                    isCompleted: true,
                    completedAt: now.addingTimeInterval(-48 * 3600),
                    createdAt: now.addingTimeInterval(-180 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-115 * 3600)
        )
    }

    private static func makePianoQueue(now: Date, creationAgeHours: Double = 110) -> BudgetedQueue {
        BudgetedQueue(
            id: pianoQueueID,
            name: String(localized: "Piano Practice", bundle: .module),
            cadence: .daily(targetMinutes: 20),
            accent: .amber,
            items: [
                QueueItem(
                    id: pianoHeadID,
                    title: String(localized: "Chopin Nocturne Op. 9 No. 2, left-hand legato", bundle: .module),
                    spentSeconds: 65 * 60,
                    createdAt: now.addingTimeInterval(-100 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Practice Hanon No. 12 slowly and evenly", bundle: .module),
                    createdAt: now.addingTimeInterval(-80 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Practice pedal transitions in Joe Hisaishi’s Summer", bundle: .module),
                    createdAt: now.addingTimeInterval(-40 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-creationAgeHours * 3600)
        )
    }

    private static func makeFitnessQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: fitnessQueueID,
            name: String(localized: "Fitness", bundle: .module),
            cadence: .weekly(targetMinutes: 150),
            accent: .sage,
            items: [
                QueueItem(
                    id: fitnessHeadID,
                    title: String(localized: "Upper-body push, pull, and core circuit A", bundle: .module),
                    spentSeconds: 90 * 60,
                    createdAt: now.addingTimeInterval(-105 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Zone 2 aerobic jog", bundle: .module),
                    spentSeconds: 65 * 60,
                    createdAt: now.addingTimeInterval(-70 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Lower-body strength and hip stretches", bundle: .module),
                    createdAt: now.addingTimeInterval(-30 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-105 * 3600)
        )
    }

    private static func makeSecondHalfQueues(now: Date) -> [BudgetedQueue] {
        [makeCourseQueue(now: now), makePaperQueue(now: now), makeWritingQueue(now: now), makeEnglishQueue(now: now)]
    }

    private static func makeCourseQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: courseQueueID,
            name: String(localized: "Coursework", bundle: .module),
            cadence: .weekly(targetMinutes: 120),
            accent: .slate,
            items: [
                QueueItem(
                    id: courseHeadID,
                    title: String(localized: "MIT 6.824 Raft Consensus Lab 2B", bundle: .module),
                    spentSeconds: 45 * 60,
                    createdAt: now.addingTimeInterval(-95 * 3600)
                ),
                QueueItem(
                    title: String(localized: "WWDC SwiftUI 26 Liquid Glass session", bundle: .module),
                    createdAt: now.addingTimeInterval(-64 * 3600)
                ),
                QueueItem(
                    title: String(localized: "DynamoDB single-table transactions and secondary indexes", bundle: .module),
                    createdAt: now.addingTimeInterval(-28 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-100 * 3600)
        )
    }

    private static func makePaperQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: paperQueueID,
            name: String(localized: "Journal Reading", bundle: .module),
            cadence: .weekly(targetMinutes: 120),
            accent: .terracotta,
            items: [
                QueueItem(
                    id: paperHeadID,
                    title: String(localized: "Spanner: Globally-Distributed Database", bundle: .module),
                    spentSeconds: 30 * 60,
                    createdAt: now.addingTimeInterval(-88 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Dynamo: Highly Available Key-Value Store", bundle: .module),
                    createdAt: now.addingTimeInterval(-56 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Review Attention Is All You Need", bundle: .module),
                    createdAt: now.addingTimeInterval(-24 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-95 * 3600)
        )
    }

    private static func makeWritingQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: writingQueueID,
            name: String(localized: "Writing", bundle: .module),
            cadence: .weekly(targetMinutes: 90),
            accent: .amber,
            items: [
                QueueItem(
                    id: writingHeadID,
                    title: String(localized: "Draft an article on offline evaluation", bundle: .module),
                    spentSeconds: 20 * 60,
                    createdAt: now.addingTimeInterval(-82 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Review Apple’s native Liquid Glass details", bundle: .module),
                    createdAt: now.addingTimeInterval(-44 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-90 * 3600)
        )
    }

    private static func makeEnglishQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: englishQueueID,
            name: String(localized: "English Listening", bundle: .module),
            cadence: .daily(targetMinutes: 30),
            accent: .sage,
            items: [
                QueueItem(
                    id: englishHeadID,
                    title: String(localized: "Shadow this week’s Economist technology feature", bundle: .module),
                    spentSeconds: 40 * 60,
                    createdAt: now.addingTimeInterval(-78 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Shadow BBC 6 Minute English", bundle: .module),
                    createdAt: now.addingTimeInterval(-52 * 3600)
                ),
                QueueItem(
                    title: String(localized: "Summarize a tech podcast from listening", bundle: .module),
                    createdAt: now.addingTimeInterval(-18 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-85 * 3600)
        )
    }
    private static func makeQueueSessions(now: Date, calendar: Calendar) -> [FocusSession] {
        let weekBounds = BudgetCadence.weekBounds(for: now, calendar: calendar)
        let dayStart = calendar.startOfDay(for: now)
        let earlierToday = max(dayStart.addingTimeInterval(600), now.addingTimeInterval(-35 * 60))
        let hasPriorDayInWeek = dayStart > weekBounds.start
        let priorDayAnchor = hasPriorDayInWeek
            ? max(weekBounds.start.addingTimeInterval(3600), dayStart.addingTimeInterval(-12 * 3600))
            : max(weekBounds.start.addingTimeInterval(600), now.addingTimeInterval(-4 * 3600))

        var specs: [SessionSpec] = [
            SessionSpec(
                id: "c1000001-0000-0000-0000-000000000001",
                queueID: pianoQueueID,
                itemID: pianoHeadID,
                title: String(localized: "Chopin Nocturne Op. 9 No. 2, left-hand legato", bundle: .module),
                endedAt: earlierToday,
                minutes: 25
            ),
            SessionSpec(
                id: "c1000002-0000-0000-0000-000000000002",
                queueID: englishQueueID,
                itemID: englishHeadID,
                title: String(localized: "Shadow this week’s Economist technology feature", bundle: .module),
                endedAt: max(dayStart.addingTimeInterval(300), now.addingTimeInterval(-80 * 60)),
                minutes: 10
            ),
            SessionSpec(
                id: "c1000003-0000-0000-0000-000000000003",
                queueID: readingQueueID,
                itemID: readingHeadID,
                title: String(localized: "Designing Data-Intensive Applications, Chapter 7", bundle: .module),
                endedAt: priorDayAnchor,
                minutes: 75
            ),
            SessionSpec(
                id: "c1000004-0000-0000-0000-000000000004",
                queueID: fitnessQueueID,
                itemID: fitnessHeadID,
                title: String(localized: "Upper-body push, pull, and core circuit A", bundle: .module),
                endedAt: priorDayAnchor,
                minutes: 155
            ),
            SessionSpec(
                id: "c1000005-0000-0000-0000-000000000005",
                queueID: courseQueueID,
                itemID: courseHeadID,
                title: String(localized: "MIT 6.824 Raft Consensus Lab 2B", bundle: .module),
                endedAt: priorDayAnchor,
                minutes: 45
            ),
            SessionSpec(
                id: "c1000006-0000-0000-0000-000000000006",
                queueID: paperQueueID,
                itemID: paperHeadID,
                title: String(localized: "Spanner: Globally-Distributed Database", bundle: .module),
                endedAt: priorDayAnchor,
                minutes: 30
            ),
            SessionSpec(
                id: "c1000007-0000-0000-0000-000000000007",
                queueID: writingQueueID,
                itemID: writingHeadID,
                title: String(localized: "Draft an article on offline evaluation", bundle: .module),
                endedAt: priorDayAnchor,
                minutes: 20
            )
        ]

        if hasPriorDayInWeek {
            specs.append(contentsOf: makePriorDayDailySpecs(anchor: priorDayAnchor))
        }

        return specs.map(makeSession(from:))
    }

    private static func makePriorDayDailySpecs(anchor: Date) -> [SessionSpec] {
        [
            SessionSpec(
                id: "c1000008-0000-0000-0000-000000000008",
                queueID: podcastQueueID,
                itemID: podcastHeadID,
                title: String(localized: "Notes on Lex Fridman #442", bundle: .module),
                endedAt: anchor,
                minutes: 50
            ),
            SessionSpec(
                id: "c1000009-0000-0000-0000-000000000009",
                queueID: pianoQueueID,
                itemID: pianoHeadID,
                title: String(localized: "Chopin Nocturne Op. 9 No. 2, left-hand legato", bundle: .module),
                endedAt: anchor,
                minutes: 40
            ),
            SessionSpec(
                id: "c1000010-0000-0000-0000-000000000010",
                queueID: englishQueueID,
                itemID: englishHeadID,
                title: String(localized: "Shadow this week’s Economist technology feature", bundle: .module),
                endedAt: anchor,
                minutes: 90
            )
        ]
    }

    private static func makeSession(from spec: SessionSpec) -> FocusSession {
        let seconds = TimeInterval(spec.minutes * 60)
        return FocusSession(
            id: UUID(uuidString: spec.id) ?? UUID(),
            taskID: spec.itemID,
            taskTitle: spec.title,
            startedAt: spec.endedAt.addingTimeInterval(-seconds),
            endedAt: spec.endedAt,
            plannedSeconds: min(seconds, 25 * 60),
            actualSeconds: seconds,
            outcome: .completed,
            queueID: spec.queueID,
            queueItemID: spec.itemID
        )
    }
}
#endif
