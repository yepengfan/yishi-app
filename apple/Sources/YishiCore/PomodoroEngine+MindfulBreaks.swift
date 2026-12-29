import Foundation

extension PomodoroEngine {
    public func attachMindfulBreakRecorder(_ recorder: MindfulBreakRecorder) {
        mindfulBreakRecorder = recorder
        recoverMindfulBreaks()
    }

    /// Waits for the data file, because a closed file looks like a timer that is gone.
    func recoverMindfulBreaks() {
        guard storageStatus.isReady else { return }
        mindfulBreakRecorder?.recover(at: currentDate)
        if scheduledBreak != nil || phase == .breakTime { syncMindfulBreakTracking() }
    }

    public var mindfulBreakRecoveryDeadline: Date? {
        guard phase == .ready, storageStatus.isReady else { return nil }
        return mindfulBreakRecorder?.recoveryDeadline
    }

    public func refreshMindfulBreaks() async {
        guard storageStatus.isReady, let recorder = mindfulBreakRecorder else { return }
        recorder.refreshAuthorizationIfEnabled()
        tick()
        if phase == .ready {
            recorder.recover(at: currentDate)
        } else if phase != .breakOver {
            syncMindfulBreakTracking()
        }
        await recorder.flush()
    }

    public func setMindfulBreaksEnabled(_ enabled: Bool) async {
        guard let recorder = mindfulBreakRecorder else { return }
        tick()
        await recorder.setEnabled(enabled)
        if recorder.isEnabled, phase != .ready { syncMindfulBreakTracking() }
    }

    func syncMindfulBreakTracking() {
        guard storageStatus.isReady else { return }
        mindfulBreakRecorder?.track(scheduledBreak ?? (phase == .breakTime ? breakContext : nil))
    }
}
