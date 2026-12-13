import Foundation
import Observation

public enum MindfulBreakAuthorization: Equatable, Sendable {
    case unavailable, notDetermined, denied, authorized
}

public struct MindfulBreakSample: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let endedAt: Date

    public var duration: TimeInterval { endedAt.timeIntervalSince(startedAt) }
    public var roundedMinutes: Int { Int((duration / 60).rounded()) }
    public var syncIdentifier: String { "yishi.break.\(id.uuidString)" }
    public var syncVersion: Int { 1 }
}

@MainActor
public protocol MindfulBreakWriting {
    var authorization: MindfulBreakAuthorization { get }
    func requestAuthorization() async throws
    func write(_ sample: MindfulBreakSample) async throws
}

/// A device-local journal for an in-flight break and completed samples awaiting HealthKit.
@MainActor
@Observable
public final class MindfulBreakRecorder {
    private struct Journal: Codable, Equatable {
        var enabled = false
        var scheduled: MindfulBreakSample?
        var pending: [MindfulBreakSample] = []
    }

    private static let journalKey = "mindfulBreakJournal"
    private let writer: any MindfulBreakWriting
    private let defaults: UserDefaults
    private var journal: Journal
    @ObservationIgnored private var flushTask: Task<Void, Never>?

    public private(set) var authorization: MindfulBreakAuthorization = .notDetermined
    public private(set) var requestingAuthorization = false
    public private(set) var lastRecorded: MindfulBreakSample?
    public var isEnabled: Bool { journal.enabled && authorization == .authorized }
    var pendingSamples: [MindfulBreakSample] { journal.pending }
    var recoveryDeadline: Date? { journal.scheduled?.endedAt }

    public init(writer: any MindfulBreakWriting, defaults: UserDefaults = .standard) {
        self.writer = writer
        self.defaults = defaults
        let data = defaults.data(forKey: Self.journalKey)
        self.journal = data.flatMap { try? JSONDecoder().decode(Journal.self, from: $0) } ?? Journal()
        refreshAuthorizationIfEnabled()
    }

    public func refreshAuthorization() {
        authorization = writer.authorization
        if authorization == .denied {
            // Revoking access cancels any work still awaiting a write.
            updateJournal {
                $0.scheduled = nil
                $0.pending.removeAll()
            }
        }
    }

    func refreshAuthorizationIfEnabled() {
        guard journal.enabled else { return }
        refreshAuthorization()
    }

    public func setEnabled(_ enabled: Bool) async {
        refreshAuthorization()
        guard enabled else {
            updateJournal { $0 = Journal() }
            return
        }
        if authorization == .notDetermined, !requestingAuthorization {
            requestingAuthorization = true
            try? await writer.requestAuthorization()
            refreshAuthorization()
            requestingAuthorization = false
        }
        enableIfAuthorized()
    }

    func enableIfAuthorized() {
        guard authorization == .authorized else { return }
        updateJournal { $0.enabled = true }
    }

    func track(_ rest: BreakContext?) {
        guard isEnabled else { return }
        updateJournal { $0.scheduled = rest.map { Self.sample(for: $0, endingAt: $0.endsAt) } }
    }

    func finish(_ rest: BreakContext, at date: Date) {
        guard journal.enabled else { return }
        refreshAuthorization()
        let sample = Self.sample(for: rest, endingAt: min(date, rest.endsAt))
        enqueue(sample)
    }

    func recover(at date: Date) {
        guard journal.scheduled != nil else { return }
        refreshAuthorization()
        guard let sample = journal.scheduled else { return }
        if date >= sample.endedAt {
            enqueue(sample)
        } else if date < sample.startedAt {
            // On a cold launch before the break started, the transient focus timer is gone.
            track(nil)
        }
    }

    public func flush() async {
        startFlush()
        await flushTask?.value
    }

    private static func sample(for rest: BreakContext, endingAt end: Date) -> MindfulBreakSample {
        MindfulBreakSample(id: rest.sessionID, startedAt: rest.startedAt, endedAt: end)
    }

    private func enqueue(_ sample: MindfulBreakSample) {
        guard isEnabled else { return }
        updateJournal {
            if $0.scheduled?.id == sample.id { $0.scheduled = nil }
            if sample.duration >= 60, !$0.pending.contains(where: { $0.id == sample.id }) {
                $0.pending.append(sample)
            }
        }
        startFlush()
    }

    private func startFlush() {
        guard flushTask == nil, isEnabled, !journal.pending.isEmpty else { return }
        flushTask = Task {
            await writePending()
            flushTask = nil
        }
    }

    private func writePending() async {
        var attempted: Set<UUID> = []
        while let sample = journal.pending.first(where: { !attempted.contains($0.id) }) {
            refreshAuthorization()
            guard isEnabled else { return }
            attempted.insert(sample.id)
            do {
                try await writer.write(sample)
                updateJournal { $0.pending.removeAll { $0.id == sample.id } }
                lastRecorded = sample
            } catch {
                // Leave this sample in the journal for the next foreground flush.
            }
        }
    }

    private func updateJournal(_ update: (inout Journal) -> Void) {
        var next = journal
        update(&next)
        guard next != journal else { return }
        // All fields are Codable value types with finite timestamps supplied by the timer clock.
        guard let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: Self.journalKey)
        journal = next
    }
}
