import RealityKit
import SwiftUI
import YishiCore
import YishiUI

public extension View {
    /// Lets the replay page show its 3D room.
    func dayReplayRoom() -> some View {
        environment(\.dayReplayRoom) { AnyView(DayReplayRoomView(stage: $0)) }
    }
}

/// Loads the room and shows it once its first finished frames are ready.
struct DayReplayRoomView: View {
    let stage: DayReplayStage

    @State private var room: DayReplayRoom?
    @State private var isOnScreen = false

    var body: some View {
        ZStack {
            if let room, rendersRoom {
                DayReplayRoomCanvas(stage: stage, room: room)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .task {
            guard room == nil else { return }
            do {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--demo-replay-room-fails") {
                    throw DayReplayRoomFile.Failure.noGraphics
                }
                #endif
                room = try await DayReplayRoom.load()
            } catch is CancellationError {
                return
            } catch {
                stage.onFailure()
            }
        }
    }

    private var rendersRoom: Bool {
        #if os(macOS)
        // RealityKit keeps drawing behind other windows, so a covered window drops the view and keeps the room.
        isOnScreen && stage.isVisible
        #else
        // iOS stops drawing in the background by itself. Keeping the view keeps the app switcher's picture.
        isOnScreen
        #endif
    }
}

struct DayReplayRoomCanvas: View {
    let stage: DayReplayStage
    let room: DayReplayRoom

    @Environment(\.displayScale) private var displayScale
    @State private var frames = Frames()
    @State private var isEffectArmed = false
    /// False until frames with the light effects are on screen, so the raw room never flashes.
    @State private var isShown = false

    /// Per-frame state that must not invalidate the view.
    @MainActor
    private final class Frames {
        var stage: DayReplayStage?
        var journey: DayReplayJourney?
        var aspect: Float = 1
        var step: Int?
        var count = 0
        var effectStart = 0
        var hasEffect = false
        var subscription: EventSubscription?
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = Self.renderScale(size: geometry.size, displayScale: displayScale)
            reality
                .frame(width: geometry.size.width * scale, height: geometry.size.height * scale)
                .scaleEffect(1 / scale, anchor: .topLeading)
                .onChange(of: geometry.size, initial: true) { _, size in
                    if size.height > 0 { frames.aspect = Float(size.width / size.height) }
                }
        }
        .opacity(isShown ? 1 : 0)
        .onChange(of: stage.replay, initial: true) { _, replay in frames.journey = DayReplayJourney(replay) }
        .onDisappear {
            // The subscription holds this view's state, and the room outlives a covered window.
            frames.subscription = nil
            room.root.removeFromParent()
        }
    }

    private var reality: some View {
        RealityView { content in
            content.camera = .virtual
            frames.stage = stage
            show()
            content.add(room.root)
            frames.subscription = content.subscribe(to: SceneEvents.Update.self) { _ in
                show()
                frames.count += 1
                if frames.count == 2 { isEffectArmed = true }
                let finished = room.post.finishedFrames.withLock { $0 }
                if frames.hasEffect, !isShown, finished >= frames.effectStart + 2 { isShown = true }
            }
        } update: { content in
            frames.stage = stage
            // Setting the effect inside the make closure traps in ARView's render callbacks, so it waits for two frames.
            guard isEffectArmed, !frames.hasEffect else { return }
            frames.effectStart = room.post.finishedFrames.withLock { $0 }
            frames.hasEffect = true
            content.renderingEffects.customPostProcessing = .effect(DayReplayPostEffect(post: room.post))
        }
    }

    private func show() {
        guard let stage = frames.stage else { return }
        let journey = frames.journey ?? DayReplayJourney(stage.replay)
        frames.journey = journey
        let now = stage.instant()
        if let step = now.step {
            room.post.keepPictures()
            if let last = frames.step, last != step { room.post.beginFade() }
        }
        frames.step = now.step
        let state = DayReplayFrameState(minute: now.minute, idle: now.idle, replay: stage.replay, journey: journey)
        room.show(state, aspect: frames.aspect)
    }

    /// Draws at most three million pixels. Memory and GPU time grow with the pixel count, and a full-screen
    /// window on a 5K display has fourteen million.
    static func renderScale(size: CGSize, displayScale: CGFloat) -> CGFloat {
        let pixels = size.width * size.height * displayScale * displayScale
        return pixels > 3_000_000 ? (3_000_000 / pixels).squareRoot() : 1
    }
}
