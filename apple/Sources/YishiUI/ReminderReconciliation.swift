import Foundation

/// Runs one reconciliation at a time. A request during a run starts another run after it.
@MainActor
final class ReminderReconciliation {
    /// The state changed during the run, so its result is out of date.
    private(set) var needsRun = false
    private var isRunning = false
    private var isAskingPerson = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private let work: @MainActor () async -> Void

    init(work: @escaping @MainActor () async -> Void) {
        self.work = work
    }

    func request() {
        needsRun = true
        guard !isRunning else { return }
        isRunning = true
        Task {
            while needsRun {
                needsRun = false
                await work()
            }
            isRunning = false
            resumeWaiters()
        }
    }

    /// Returns when the alerts match the state at the time of the call, or when only the person can go on.
    func finish() async {
        request()
        guard !isAskingPerson else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// A background action must not wait for the answer to a permission question.
    func askPerson(_ question: () async throws -> Void) async rethrows {
        isAskingPerson = true
        resumeWaiters()
        defer { isAskingPerson = false }
        try await question()
    }

    private func resumeWaiters() {
        let finished = waiters
        waiters = []
        finished.forEach { $0.resume() }
    }
}
