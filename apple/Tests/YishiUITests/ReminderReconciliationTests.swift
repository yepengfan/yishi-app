import Foundation
import Testing
@testable import YishiUI

@MainActor
struct ReminderReconciliationTests {
    @MainActor
    private final class Log {
        var state = "old"
        var scheduled: [String] = []
        var answer: CheckedContinuation<Void, Never>?
        var reconciliation: ReminderReconciliation?
    }

    @Test func finishReturnsAfterTheAlertsMatchTheStateAtTheCall() async {
        let log = Log()
        let reconciliation = ReminderReconciliation {
            let read = log.state
            for _ in 0..<5 { await Task.yield() }
            log.scheduled.append(read)
        }
        await reconciliation.finish()
        #expect(log.scheduled == ["old"])

        reconciliation.request()
        await Task.yield()
        log.state = "new"
        await reconciliation.finish()
        #expect(log.scheduled.last == "new")
        #expect(log.scheduled.count <= 3)
    }

    @Test func finishDoesNotWaitForThePermissionAnswer() async {
        let log = Log()
        let reconciliation = ReminderReconciliation {
            if log.answer == nil {
                await log.reconciliation?.askPerson { await withCheckedContinuation { log.answer = $0 } }
            }
            log.scheduled.append(log.state)
        }
        log.reconciliation = reconciliation
        await reconciliation.finish()
        while log.answer == nil { await Task.yield() }
        await reconciliation.finish()
        #expect(log.scheduled.isEmpty)
        log.answer?.resume()
        while log.scheduled.isEmpty { await Task.yield() }
        log.reconciliation = nil
    }
}
