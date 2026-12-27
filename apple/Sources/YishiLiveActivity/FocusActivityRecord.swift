import Foundation
import YishiCore

/// The last Live Activity shown on this device, kept across launches.
///
/// ActivityKit gives no reason when an activity is gone, so the app tells the reasons apart. The system removes one when
/// Live Activities are switched off, which the coordinator answers by deleting the record, and after eight hours. It
/// also does so for an app update and a restart of the device, and both end the process. What is left is the person.
struct FocusActivityRecord: Codable, Equatable, Sendable {
    static let systemLifetime: TimeInterval = 8 * 3_600

    let activityID: String
    let requestedAt: Date
    var snapshot: FocusLiveActivitySnapshot
    /// The person removed it. This still holds after a relaunch.
    var isDismissed = false

    /// Call when the activity is gone. `couldBeDismissed` says that this process had it when the app was last left.
    mutating func noteRemoval(at now: Date, couldBeDismissed: Bool) {
        if couldBeDismissed, now < requestedAt.addingTimeInterval(Self.systemLifetime) { isDismissed = true }
    }

    func keepsHidden(_ snapshot: FocusLiveActivitySnapshot) -> Bool {
        isDismissed && isSameTimer(snapshot)
    }

    /// Whether the timer runs on as it was, whatever else changed about its task.
    private func isSameTimer(_ other: FocusLiveActivitySnapshot) -> Bool {
        other.sessionID == snapshot.sessionID && other.mode == snapshot.mode
            && other.startedAt == snapshot.startedAt && other.plannedEndAt == snapshot.plannedEndAt
            && other.pausedRemainingSeconds == snapshot.pausedRemainingSeconds
            && other.pausedOverrunSeconds == snapshot.pausedOverrunSeconds
    }
}

@MainActor
final class FocusActivityRecordStore {
    private static let key = "focusLiveActivityRecord"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var record: FocusActivityRecord? {
        get {
            defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(FocusActivityRecord.self, from: $0) }
        }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key) }
    }
}
