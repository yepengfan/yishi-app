import SwiftUI
import YishiCore

/// What the replay shows right now.
public struct DayReplayInstant: Equatable, Sendable {
    public let minute: Double
    /// Seconds for breathing and other small movement that goes on while playback is paused.
    public let idle: Double
    /// Set under Reduce Motion. The picture cross-fades when it changes instead of moving.
    public let step: Int?
}

/// What the replay page asks of the 3D room.
///
/// The room lives in the `YishiReplayRoom` module, which only the apps link. The widget extension links
/// `YishiUI` too, and should not carry a 3D scene and its assets.
public struct DayReplayStage {
    public let replay: DayReplay
    /// False while nobody can see the room, which then stops rendering.
    public let isVisible: Bool
    /// Read once per rendered frame.
    public let instant: @MainActor () -> DayReplayInstant
    public let onFailure: @MainActor () -> Void
}

public extension EnvironmentValues {
    private struct RoomKey: EnvironmentKey {
        static let defaultValue: (@MainActor @Sendable (DayReplayStage) -> AnyView)? = nil
    }

    /// Builds the 3D room. The page works without it and shows the backdrop instead.
    var dayReplayRoom: (@MainActor @Sendable (DayReplayStage) -> AnyView)? {
        get { self[RoomKey.self] }
        set { self[RoomKey.self] = newValue }
    }
}
