#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation
import YishiCore

/// Shared ActivityKit attributes bridging the main iOS app and `YishiWidgetsExtension`.
public struct FocusActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var target: TimerTarget?
        public var taskTitle: String
        public var mode: FocusLiveActivitySnapshot.Mode
        public var startedAt: Date
        public var plannedEndAt: Date
        public var automaticBreakEndAt: Date?
        public var pausedRemainingSeconds: TimeInterval?
        public var pausedOverrunSeconds: TimeInterval?
        public var completedPomodoros: Int
        public var partialEffort: FocusLiveActivitySnapshot.PartialEffort?
        public var estimatedPomodoros: Int?

        public init(
            target: TimerTarget? = nil,
            taskTitle: String,
            mode: FocusLiveActivitySnapshot.Mode,
            startedAt: Date,
            plannedEndAt: Date,
            automaticBreakEndAt: Date? = nil,
            pausedRemainingSeconds: TimeInterval? = nil,
            pausedOverrunSeconds: TimeInterval? = nil,
            completedPomodoros: Int,
            partialEffort: FocusLiveActivitySnapshot.PartialEffort? = nil,
            estimatedPomodoros: Int?
        ) {
            self.target = target
            self.taskTitle = taskTitle
            self.mode = mode
            self.startedAt = startedAt
            self.plannedEndAt = plannedEndAt
            self.automaticBreakEndAt = automaticBreakEndAt
            self.pausedRemainingSeconds = pausedRemainingSeconds
            self.pausedOverrunSeconds = pausedOverrunSeconds
            self.completedPomodoros = completedPomodoros
            self.partialEffort = partialEffort
            self.estimatedPomodoros = estimatedPomodoros
        }

        public init(snapshot: FocusLiveActivitySnapshot) {
            self.target = snapshot.target
            self.taskTitle = snapshot.taskTitle
            self.mode = snapshot.mode
            self.startedAt = snapshot.startedAt
            self.plannedEndAt = snapshot.plannedEndAt
            self.automaticBreakEndAt = snapshot.automaticBreakEndAt
            self.pausedRemainingSeconds = snapshot.pausedRemainingSeconds
            self.pausedOverrunSeconds = snapshot.pausedOverrunSeconds
            self.completedPomodoros = snapshot.completedPomodoros
            self.partialEffort = snapshot.partialEffort
            self.estimatedPomodoros = snapshot.estimatedPomodoros
        }
    }

    public let sessionID: UUID

    public init(sessionID: UUID) {
        self.sessionID = sessionID
    }

    public func makeSnapshot(state: ContentState) -> FocusLiveActivitySnapshot {
        FocusLiveActivitySnapshot(
            sessionID: sessionID,
            target: state.target,
            taskTitle: state.taskTitle,
            mode: state.mode,
            startedAt: state.startedAt,
            plannedEndAt: state.plannedEndAt,
            automaticBreakEndAt: state.automaticBreakEndAt,
            pausedRemainingSeconds: state.pausedRemainingSeconds,
            pausedOverrunSeconds: state.pausedOverrunSeconds,
            completedPomodoros: state.completedPomodoros,
            partialEffort: state.partialEffort,
            estimatedPomodoros: state.estimatedPomodoros
        )
    }
}
#endif
