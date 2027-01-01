import SwiftUI
import YishiCore

/// Plays one ended day back as a 3D room with a clock, a timeline and transport controls. Read-only.
struct DayReplayScreen: View {
    let replay: DayReplay
    let quadrants: [UUID: EisenhowerQuadrant]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dayReplayRoom) private var room
    @State private var clock: DayReplayClock
    @State private var opened = Date.now
    @State private var roomFailed = false
    @State private var isWindowVisible = true
    @State private var viewportHeight: CGFloat = 0
    @State private var transportHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 46
    @ScaledMetric(relativeTo: .headline) private var dotSize: CGFloat = 9

    init(replay: DayReplay, quadrants: [UUID: EisenhowerQuadrant]) {
        self.replay = replay
        self.quadrants = quadrants
        _clock = State(initialValue: DayReplayClock(length: replay.length))
    }

    private var text: DayReplayText { DayReplayText(replay: replay) }
    private var showsRoom: Bool { room != nil && !roomFailed }
    private var isVisible: Bool { scenePhase != .background && isWindowVisible }

    var body: some View {
        page
            .background(YishiPalette.canvasBackground.ignoresSafeArea())
            .navigationTitle(Text(
                replay.interval.start,
                format: Date.FormatStyle(calendar: replay.calendar, timeZone: replay.calendar.timeZone)
                    .weekday(.abbreviated).month(.abbreviated).day()
            ))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            .background { cancelButton }
            .background { EscapeKeyReader { dismiss() } }
            .background { WindowVisibilityReader(isVisible: $isWindowVisible) }
            #endif
            // Keyed on the end of the day, which every play, seek and step moves. A wake a moment early sleeps for
            // what is left.
            .task(id: clock.endDate) {
                while clock.isPlaying, !clock.isFinished(at: .now) {
                    try? await Task.sleep(for: .seconds(clock.remainingTime(at: .now)))
                    if Task.isCancelled { return }
                }
                clock.settle(at: .now)
            }
            .onChange(of: isVisible) { _, visible in
                if !visible, clock.isPlaying { clock.pause(at: .now) }
            }
            .onDisappear {
                if clock.isPlaying { clock.pause(at: .now) }
            }
    }

    // MARK: - Layout

    @ViewBuilder private var page: some View {
        if typeSize.isAccessibilitySize {
            // Large text can leave the room no space. As on Planning, the page then scrolls and the room keeps a
            // usable height.
            ScrollView {
                column(stageHeight: max(Layout.minimumStage, viewportHeight - transportHeight - Layout.stageTop))
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
            } action: { _, height in
                viewportHeight = height
            }
        } else {
            column(stageHeight: nil)
        }
    }

    private func column(stageHeight: CGFloat?) -> some View {
        VStack(spacing: 0) {
            stage
                .frame(height: stageHeight)
                .padding(.horizontal, Layout.stageMargin)
                .padding(.top, Layout.stageTop)
            transport
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { transportHeight = $0 }
        }
    }

    private var transport: some View {
        VStack(spacing: 0) {
            live { minute in
                VStack(spacing: 10) {
                    label(at: minute)
                    DayReplayTimeline(
                        replay: replay, minute: minute, clockText: text.clock(at: minute),
                        onSeek: { clock.seek(to: $0, at: .now) }, onStep: { clock.step(hours: $0, at: .now) }
                    )
                }
                .padding(.horizontal, 24)
            }
            live { _ in controls }
                .padding(.top, Layout.controlsTop)
                .padding(.bottom, Layout.controlsBottom)
        }
    }

    // MARK: - Time

    /// The minute on screen. Reduce Motion moves in whole hours.
    private func shownMinute(at date: Date) -> Double {
        let minute = clock.minute(at: date)
        guard reduceMotion, minute < replay.length else { return minute }
        return (minute / 60 + 1e-6).rounded(.down) * 60
    }

    private func instant() -> DayReplayInstant {
        let now = Date.now, minute = shownMinute(at: now)
        guard reduceMotion else { return DayReplayInstant(minute: minute, idle: now.timeIntervalSince(opened), step: nil) }
        return DayReplayInstant(minute: minute, idle: minute / 60 * 1.3, step: Int(minute))
    }

    private func live(@ViewBuilder _ content: @escaping (Double) -> some View) -> some View {
        TimelineView(.animation(paused: !clock.isPlaying)) { context in
            content(shownMinute(at: context.date))
        }
    }

    // MARK: - Stage

    private var stage: some View {
        ZStack {
            live { minute in
                YishiPalette.replayBackdrop(hour: replay.hour(at: minute))
            }
            if let room, showsRoom {
                room(DayReplayStage(replay: replay, isVisible: isVisible, instant: instant, onFailure: { roomFailed = true }))
            } else {
                unavailable
            }
        }
        .overlay(alignment: .topLeading) { live(clockLabel) }
        .clipShape(RoundedRectangle(cornerRadius: Layout.stageCorner, style: .continuous))
        // The clock's veil reaches past the stage, so the spoken picture gets its own element of the stage's size.
        .accessibilityHidden(true)
        .overlay {
            Color.clear
                .accessibilityElement()
                .modifier(SceneDescription(isPlaying: clock.isPlaying) { date in
                    let scene = text.scene(at: shownMinute(at: date))
                    return roomFailed ? "\(String(localized: "Room Unavailable", bundle: .module)). \(scene)" : scene
                })
                .accessibilityAddTraits([.isImage, .updatesFrequently])
                .accessibilityIdentifier("replay-room")
                .allowsHitTesting(false)
        }
    }

    /// The timeline and the summary work without the room.
    private var unavailable: some View {
        ContentUnavailableView {
            Label(String(localized: "Room Unavailable", bundle: .module), systemImage: "cube.transparent")
        } description: {
            Text("The timeline and summary still work.", bundle: .module)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
    }

    private func clockLabel(_ minute: Double) -> some View {
        let hour = replay.hour(at: minute)
        return Text(text.clock(at: minute))
            // Grows with the text size, but stops before it covers the room.
            .font(.system(size: min(clockSize, 56), weight: .light))
            .tracking(-1)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Without the room the digits sit on plain material, which the primary color reads on.
            .foregroundStyle(!showsRoom ? AnyShapeStyle(.primary) : AnyShapeStyle(YishiPalette.replayClockInk(hour: hour)))
            .background {
                // Wider than the digits, so the soft edge stays outside them.
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(!showsRoom ? .clear : YishiPalette.replayClockVeil(hour: hour))
                    .padding(-30)
                    .blur(radius: 14)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .allowsHitTesting(false)
    }

    // MARK: - Label

    /// Long titles and time ranges wrap at accessibility sizes. The space stays reserved, so playback does not shift
    /// the page.
    private var labelLines: Int { typeSize.isAccessibilitySize ? 2 : 1 }

    private func label(at minute: Double) -> some View {
        let quadrant = text.isFinished(at: minute) ? nil : replay.span(at: minute).taskID.flatMap { quadrants[$0] }
        let dotLift = dotSize * 0.05
        return VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let quadrant {
                    Circle()
                        .fill(YishiPalette.quadrantDot(for: quadrant))
                        .frame(width: dotSize, height: dotSize)
                        // Sits on the first line when a long title wraps.
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
                }
                Text(text.title(at: minute))
                    .font(.headline)
                    .lineLimit(labelLines, reservesSpace: true)
            }
            // The empty line keeps the page still when there is no detail.
            Text(verbatim: text.detail(at: minute).isEmpty ? " " : text.detail(at: minute))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(labelLines, reservesSpace: true)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("replay-label")
    }

    // MARK: - Transport

    private var controls: some View {
        let isFinished = clock.isFinished(at: .now), isPlaying = clock.isPlaying && !isFinished
        return HStack(spacing: Layout.controlSpacing) {
            stepButton(
                hours: -1, symbol: "gobackward", key: .leftArrow, title: Text("Back One Hour", bundle: .module), id: "replay-back"
            )
            Button { clock.toggle(at: .now) } label: {
                Image(systemName: isPlaying ? "pause.fill" : isFinished ? "arrow.counterclockwise" : "play.fill")
                    .font(.system(size: Layout.playGlyph, weight: .semibold))
                    .frame(width: Layout.playSide, height: Layout.playSide)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(YishiPalette.focus)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(playTitle(isPlaying: isPlaying, isFinished: isFinished))
            .accessibilityIdentifier("replay-play")
            stepButton(
                hours: 1, symbol: "goforward", key: .rightArrow,
                title: Text("Forward One Hour", bundle: .module), id: "replay-forward"
            )
        }
    }

    private func playTitle(isPlaying: Bool, isFinished: Bool) -> Text {
        if isPlaying { return Text("Pause", bundle: .module) }
        return isFinished ? Text("Play Again", bundle: .module) : Text("Play", bundle: .module)
    }

    private func stepButton(hours: Int, symbol: String, key: KeyEquivalent, title: Text, id: String) -> some View {
        Button { clock.step(hours: hours, at: .now) } label: {
            Image(systemName: symbol)
                .font(.system(size: Layout.stepGlyph))
                .overlay {
                    // SF Symbols has no variant for one hour.
                    Text(verbatim: "1").font(.system(size: Layout.stepGlyph * 0.42, weight: .semibold)).offset(y: 1)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key, modifiers: [])
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    #if os(macOS)
    /// Command-Period, the other cancel key of the Mac.
    private var cancelButton: some View {
        Button(String(localized: "Back", bundle: .module)) { dismiss() }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .accessibilityHidden(true)
    }
    #endif

    private enum Layout {
        static let stageTop: CGFloat = 4
        /// The smallest room that still reads as a room.
        static let minimumStage: CGFloat = 200
        #if os(iOS)
        static let stageCorner: CGFloat = 26
        static let stageMargin: CGFloat = 12
        static let controlsTop: CGFloat = 10
        static let controlsBottom: CGFloat = 12
        static let controlSpacing: CGFloat = 30
        static let playSide: CGFloat = 46
        static let playGlyph: CGFloat = 24
        static let stepGlyph: CGFloat = 26
        #else
        static let stageCorner: CGFloat = 12
        static let stageMargin: CGFloat = 14
        static let controlsTop: CGFloat = 4
        static let controlsBottom: CGFloat = 14
        static let controlSpacing: CGFloat = 22
        static let playSide: CGFloat = 32
        static let playGlyph: CGFloat = 17
        static let stepGlyph: CGFloat = 20
        #endif
    }
}

/// Keeps the spoken description in step with playback, one sentence a second.
private struct SceneDescription: ViewModifier {
    let isPlaying: Bool
    let description: (Date) -> String

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isPlaying)) { context in
            content.accessibilityLabel(description(context.date))
        }
    }
}
