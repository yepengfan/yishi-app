import Foundation

extension PomodoroEngine {
    public func attachMindfulBreakRecorder(_ recorder: MindfulBreakRecorder) {
        mindfulBreakRecorder = recorder
        recorder.recover(at: currentDate)
        if scheduledBreak != nil || phase == .breakTime { syncMindfulBreakTracking() }
    }

    public var mindfulBreakRecoveryDeadline: Date? {
        guard phase == .ready else { return nil }
        return mindfulBreakRecorder?.recoveryDeadline
    }

    public func refreshMindfulBreaks() async {
        guard let recorder = mindfulBreakRecorder else { return }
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
        mindfulBreakRecorder?.track(scheduledBreak ?? (phase == .breakTime ? breakContext : nil))
    }
}
