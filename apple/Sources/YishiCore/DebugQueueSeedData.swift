#if DEBUG
import Foundation

/// Debug-only budgeted queue fixtures for `--seed-demo` launches, previews, and tests.
/// Covers 8 distinct Contacts A-Z letters (B, D, G, J, K, L, X, Y) across daily/weekly and unmet/met states.
public enum DebugQueueSeedData {
    private static let podcastQueueID = UUID(uuidString: "a1000001-0000-0000-0000-000000000001") ?? UUID()
    private static let readingQueueID = UUID(uuidString: "a1000002-0000-0000-0000-000000000002") ?? UUID()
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

    private static func makeFirstHalfQueues(now: Date) -> [BudgetedQueue] {
        [makePodcastQueue(now: now), makeReadingQueue(now: now), makePianoQueue(now: now), makeFitnessQueue(now: now)]
    }

    private static func makePodcastQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: podcastQueueID,
            name: "播客精听",
            cadence: .daily(targetMinutes: 25),
            accent: .slate,
            items: [
                QueueItem(
                    id: podcastHeadID,
                    title: "Lex Fridman #442 精听笔记",
                    spentSeconds: 50 * 60,
                    createdAt: now.addingTimeInterval(-96 * 3600)
                ),
                QueueItem(title: "Huberman Lab 睡眠节律与昼夜节律", createdAt: now.addingTimeInterval(-72 * 3600)),
                QueueItem(title: "Acquired NVIDIA 深度专题（上）", createdAt: now.addingTimeInterval(-48 * 3600))
            ],
            createdAt: now.addingTimeInterval(-120 * 3600)
        )
    }

    private static func makeReadingQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: readingQueueID,
            name: "读书",
            cadence: .weekly(targetMinutes: 180),
            accent: .terracotta,
            items: [
                QueueItem(
                    id: readingHeadID,
                    title: "《数据密集型应用系统设计》第 7 章",
                    spentSeconds: 75 * 60,
                    createdAt: now.addingTimeInterval(-110 * 3600)
                ),
                QueueItem(title: "《设计心理学》第四章：约束与反馈", createdAt: now.addingTimeInterval(-90 * 3600)),
                QueueItem(title: "《Staff Engineer》技术路线案例", createdAt: now.addingTimeInterval(-60 * 3600)),
                QueueItem(title: "《思考，快与慢》第二部分", createdAt: now.addingTimeInterval(-36 * 3600)),
                QueueItem(
                    title: "《极简主义数字生活》全书复盘",
                    spentSeconds: 140 * 60,
                    isCompleted: true,
                    completedAt: now.addingTimeInterval(-48 * 3600),
                    createdAt: now.addingTimeInterval(-180 * 3600)
                )
            ],
            createdAt: now.addingTimeInterval(-115 * 3600)
        )
    }

    private static func makePianoQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: pianoQueueID,
            name: "钢琴练习",
            cadence: .daily(targetMinutes: 20),
            accent: .amber,
            items: [
                QueueItem(
                    id: pianoHeadID,
                    title: "肖邦夜曲 Op.9 No.2 左手连奏",
                    spentSeconds: 65 * 60,
                    createdAt: now.addingTimeInterval(-100 * 3600)
                ),
                QueueItem(title: "哈农指法 No.12 均匀度慢练", createdAt: now.addingTimeInterval(-80 * 3600)),
                QueueItem(title: "久石让 Summer 副歌踏板衔接", createdAt: now.addingTimeInterval(-40 * 3600))
            ],
            createdAt: now.addingTimeInterval(-110 * 3600)
        )
    }

    private static func makeFitnessQueue(now: Date) -> BudgetedQueue {
        BudgetedQueue(
            id: fitnessQueueID,
            name: "健身训练",
            cadence: .weekly(targetMinutes: 150),
            accent: .sage,
            items: [
                QueueItem(
                    id: fitnessHeadID,
                    title: "上肢推拉核心循环 A",
                    spentSeconds: 90 * 60,
                    createdAt: now.addingTimeInterval(-105 * 3600)
                ),
                QueueItem(
                    title: "Zone 2 有氧慢跑 40 分钟",
                    spentSeconds: 65 * 60,
                    createdAt: now.addingTimeInterval(-70 * 3600)
                ),
                QueueItem(title: "下肢力量与髋关节拉伸", createdAt: now.addingTimeInterval(-30 * 3600))
            ],
            createdAt: now.addingTimeInterval(-105 * 3600)
        )
    }

    private static func makeSecondHalfQueues(now: Date) -> [BudgetedQueue] {
        [
            BudgetedQueue(
                id: courseQueueID,
                name: "课程学习",
                cadence: .weekly(targetMinutes: 120),
                accent: .slate,
                items: [
                    QueueItem(
                        id: courseHeadID,
                        title: "MIT 6.824 Raft 共识实验 Lab 2B",
                        spentSeconds: 45 * 60,
                        createdAt: now.addingTimeInterval(-95 * 3600)
                    ),
                    QueueItem(title: "SwiftUI 26 Liquid Glass WWDC 精讲", createdAt: now.addingTimeInterval(-64 * 3600)),
                    QueueItem(title: "DynamoDB 单表事务与二级索引", createdAt: now.addingTimeInterval(-28 * 3600))
                ],
                createdAt: now.addingTimeInterval(-100 * 3600)
            ),
            BudgetedQueue(
                id: paperQueueID,
                name: "论文精读",
                cadence: .weekly(targetMinutes: 120),
                accent: .terracotta,
                items: [
                    QueueItem(
                        id: paperHeadID,
                        title: "Spanner: Globally-Distributed Database",
                        spentSeconds: 30 * 60,
                        createdAt: now.addingTimeInterval(-88 * 3600)
                    ),
                    QueueItem(title: "Dynamo: Highly Available Key-Value Store", createdAt: now.addingTimeInterval(-56 * 3600)),
                    QueueItem(title: "Attention Is All You Need 精读复盘", createdAt: now.addingTimeInterval(-24 * 3600))
                ],
                createdAt: now.addingTimeInterval(-95 * 3600)
            ),
            BudgetedQueue(
                id: writingQueueID,
                name: "写作沉淀",
                cadence: .weekly(targetMinutes: 90),
                accent: .amber,
                items: [
                    QueueItem(
                        id: writingHeadID,
                        title: "《离线评测闭环实践》草稿",
                        spentSeconds: 20 * 60,
                        createdAt: now.addingTimeInterval(-82 * 3600)
                    ),
                    QueueItem(title: "Apple 原生 Liquid Glass 细节复盘", createdAt: now.addingTimeInterval(-44 * 3600))
                ],
                createdAt: now.addingTimeInterval(-90 * 3600)
            ),
            BudgetedQueue(
                id: englishQueueID,
                name: "英语精听",
                cadence: .daily(targetMinutes: 30),
                accent: .sage,
                items: [
                    QueueItem(
                        id: englishHeadID,
                        title: "The Economist 本周科技专题跟读",
                        spentSeconds: 40 * 60,
                        createdAt: now.addingTimeInterval(-78 * 3600)
                    ),
                    QueueItem(title: "BBC 6 Minute English 影子跟读", createdAt: now.addingTimeInterval(-52 * 3600)),
                    QueueItem(title: "技术播客无字幕盲听复述", createdAt: now.addingTimeInterval(-18 * 3600))
                ],
                createdAt: now.addingTimeInterval(-85 * 3600)
            )
        ]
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
                title: "肖邦夜曲 Op.9 No.2 左手连奏",
                endedAt: earlierToday,
                minutes: 25
            ),
            SessionSpec(
                id: "c1000002-0000-0000-0000-000000000002",
                queueID: englishQueueID,
                itemID: englishHeadID,
                title: "The Economist 本周科技专题跟读",
                endedAt: max(dayStart.addingTimeInterval(300), now.addingTimeInterval(-80 * 60)),
                minutes: 10
            ),
            SessionSpec(
                id: "c1000003-0000-0000-0000-000000000003",
                queueID: readingQueueID,
                itemID: readingHeadID,
                title: "《数据密集型应用系统设计》第 7 章",
                endedAt: priorDayAnchor,
                minutes: 75
            ),
            SessionSpec(
                id: "c1000004-0000-0000-0000-000000000004",
                queueID: fitnessQueueID,
                itemID: fitnessHeadID,
                title: "上肢推拉核心循环 A",
                endedAt: priorDayAnchor,
                minutes: 155
            ),
            SessionSpec(
                id: "c1000005-0000-0000-0000-000000000005",
                queueID: courseQueueID,
                itemID: courseHeadID,
                title: "MIT 6.824 Raft 共识实验 Lab 2B",
                endedAt: priorDayAnchor,
                minutes: 45
            ),
            SessionSpec(
                id: "c1000006-0000-0000-0000-000000000006",
                queueID: paperQueueID,
                itemID: paperHeadID,
                title: "Spanner: Globally-Distributed Database",
                endedAt: priorDayAnchor,
                minutes: 30
            ),
            SessionSpec(
                id: "c1000007-0000-0000-0000-000000000007",
                queueID: writingQueueID,
                itemID: writingHeadID,
                title: "《离线评测闭环实践》草稿",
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
                title: "Lex Fridman #442 精听笔记",
                endedAt: anchor,
                minutes: 50
            ),
            SessionSpec(
                id: "c1000009-0000-0000-0000-000000000009",
                queueID: pianoQueueID,
                itemID: pianoHeadID,
                title: "肖邦夜曲 Op.9 No.2 左手连奏",
                endedAt: anchor,
                minutes: 40
            ),
            SessionSpec(
                id: "c1000010-0000-0000-0000-000000000010",
                queueID: englishQueueID,
                itemID: englishHeadID,
                title: "The Economist 本周科技专题跟读",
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
