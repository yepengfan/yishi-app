import Foundation
import Testing
@testable import YishiCore

@MainActor
@Suite struct MindfulBreakTests {
    @Test func disabledRecorderDefersHealthAuthorizationUntilSettingsAreOpened() async throws {
        let fixture = try MindfulBreakFixture()
        fixture.writer.authorization = .denied
        await fixture.engine.refreshMindfulBreaks()
        fixture.startFocus()
        fixture.clock.advance(by: 400)
        fixture.engine.tick()

        #expect(fixture.writer.authorizationReads == 0)
        #expect(fixture.writer.samples.isEmpty)
        fixture.recorder.refreshAuthorization()
        #expect(fixture.recorder.authorization == .denied)
        #expect(fixture.writer.authorizationReads == 1)
    }

    @Test func lateTickUsesScheduledEndpointsAndWritesOnce() async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.startFocus()
        fixture.clock.advance(by: 400)
        fixture.engine.tick()
        await fixture.recorder.flush()
        fixture.engine.tick()
        await fixture.recorder.flush()

        let sample = try #require(fixture.writer.samples.first)
        #expect(sample.startedAt == fixture.start.addingTimeInterval(60))
        #expect(sample.endedAt == fixture.start.addingTimeInterval(360))
        #expect(sample.syncIdentifier == "yishi.break.\(sample.id.uuidString)")
        #expect(sample.syncVersion == 1)
        #expect(fixture.writer.samples.count == 1)
    }

    @Test(arguments: [59, 60, 91])
    func skipUsesActualLengthAndOneMinuteMinimum(seconds: Int) async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.startFocus()
        fixture.clock.advance(by: 60 + Double(seconds))
        fixture.engine.skipBreak()
        await fixture.recorder.flush()
        #expect(fixture.writer.samples.map(\.duration) == (seconds < 60 ? [] : [Double(seconds)]))
    }

    @Test func failedWriteRetriesAfterRelaunchWithTheSameMetadata() async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.writer.fail = true
        fixture.startFocus()
        fixture.clock.advance(by: 361)
        fixture.engine.tick()
        await fixture.recorder.flush()

        let retryWriter = TestMindfulBreakWriter(authorization: .authorized)
        let restored = MindfulBreakRecorder(writer: retryWriter, defaults: fixture.defaults)
        await restored.flush()
        #expect(retryWriter.samples == fixture.writer.samples)
        #expect(retryWriter.samples.count == 1)
        let relaunched = MindfulBreakRecorder(writer: retryWriter, defaults: fixture.defaults)
        await relaunched.flush()
        #expect(retryWriter.samples.count == 1)
    }

    @Test func recoversBreakAfterProcessWasSuspendedPastItsDeadline() async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.startFocus()
        let breakID = try #require(fixture.engine.scheduledBreak?.sessionID)
        #expect(fixture.writer.samples.isEmpty)
        fixture.clock.advance(by: 500)
        let restored = MindfulBreakRecorder(writer: fixture.writer, defaults: fixture.defaults)
        let engine = PomodoroEngine(clock: fixture.clock, store: InMemoryFocusStore())
        engine.attachMindfulBreakRecorder(restored)
        await restored.flush()
        #expect(fixture.writer.samples.map(\.id) == [breakID])
        #expect(fixture.writer.samples.map(\.duration) == [300])

        let relaunched = MindfulBreakRecorder(writer: fixture.writer, defaults: fixture.defaults)
        let relaunchedEngine = PomodoroEngine(clock: fixture.clock, store: InMemoryFocusStore())
        relaunchedEngine.attachMindfulBreakRecorder(relaunched)
        await relaunchedEngine.refreshMindfulBreaks()
        #expect(fixture.writer.samples.map(\.id) == [breakID])
    }

    @Test func pauseCancelsScheduledBreak() async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.startFocus()
        fixture.engine.pauseFocus()
        fixture.clock.advance(by: 500)
        let restored = MindfulBreakRecorder(writer: fixture.writer, defaults: fixture.defaults)
        let engine = PomodoroEngine(clock: fixture.clock, store: InMemoryFocusStore())
        engine.attachMindfulBreakRecorder(restored)
        await restored.flush()
        #expect(fixture.writer.samples.isEmpty)
    }

    @Test func deniedAndDisabledDoNotRecord() async throws {
        let fixture = try MindfulBreakFixture()
        fixture.writer.permissionOnRequest = .denied
        await fixture.enable()
        #expect(!fixture.recorder.isEnabled)
        #expect(fixture.recorder.authorization == .denied)
        #expect(fixture.writer.requests == 1)
        await fixture.enable()
        #expect(fixture.writer.requests == 1)
        fixture.startFocus()
        fixture.clock.advance(by: 500)
        fixture.engine.tick()
        fixture.writer.authorization = .authorized
        fixture.recorder.refreshAuthorization()
        #expect(!fixture.recorder.isEnabled)
        await fixture.recorder.flush()
        #expect(fixture.writer.samples.isEmpty)
    }

    @Test func permissionRevokedBeforeRelaunchDiscardsTheFinishedBreak() async throws {
        let fixture = try MindfulBreakFixture()
        await fixture.enable()
        fixture.startFocus()
        fixture.clock.advance(by: 500)
        fixture.writer.authorization = .denied

        let restored = MindfulBreakRecorder(writer: fixture.writer, defaults: fixture.defaults)
        let engine = PomodoroEngine(clock: fixture.clock, store: InMemoryFocusStore())
        engine.attachMindfulBreakRecorder(restored)
        await engine.refreshMindfulBreaks()
        #expect(restored.authorization == .denied)
        #expect(restored.pendingSamples.isEmpty)
        #expect(fixture.writer.samples.isEmpty)
    }
}

@MainActor
private struct MindfulBreakFixture {
    let start = Date(timeIntervalSince1970: 1_765_171_200)
    let clock: ManualFocusClock
    let writer = TestMindfulBreakWriter()
    let defaults: UserDefaults
    let recorder: MindfulBreakRecorder
    let engine: PomodoroEngine

    init() throws {
        let name = "MindfulBreakTests.\(UUID())"
        defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        clock = ManualFocusClock(initialDate: start)
        recorder = MindfulBreakRecorder(writer: writer, defaults: defaults)
        engine = PomodoroEngine(clock: clock, store: InMemoryFocusStore(), settings: FocusSettings(focusMinutes: 1))
        engine.attachMindfulBreakRecorder(recorder)
    }

    func enable() async { await recorder.setEnabled(true) }

    func startFocus() {
        guard let task = engine.addTask(title: "Plan") else { return }
        engine.openTimer(for: .task(task.id))
        engine.startFocus()
    }
}

@MainActor
private final class TestMindfulBreakWriter: MindfulBreakWriting {
    private var currentAuthorization: MindfulBreakAuthorization
    var authorization: MindfulBreakAuthorization {
        get {
            authorizationReads += 1
            return currentAuthorization
        }
        set { currentAuthorization = newValue }
    }

    private(set) var authorizationReads = 0
    var permissionOnRequest: MindfulBreakAuthorization = .authorized
    var samples: [MindfulBreakSample] = []
    var requests = 0
    var fail = false

    init(authorization: MindfulBreakAuthorization = .notDetermined) {
        currentAuthorization = authorization
    }

    func requestAuthorization() async throws {
        requests += 1
        authorization = permissionOnRequest
    }

    func write(_ sample: MindfulBreakSample) async throws {
        samples.append(sample)
        if fail { throw CocoaError(.fileWriteUnknown) }
    }
}
