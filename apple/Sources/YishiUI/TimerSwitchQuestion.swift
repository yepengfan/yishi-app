import SwiftUI
import YishiCore

/// Asked before a running or paused timer makes room for another item.
struct TimerSwitchQuestion: Equatable {
    private let itemTitle: String
    private let recordedMinutes: Int

    @MainActor init?(engine: PomodoroEngine, target: TimerTarget) {
        guard let title = engine.title(for: target) else { return nil }
        itemTitle = title
        recordedMinutes = Int(engine.elapsedFocusSeconds() / 60)
    }

    func title(locale: Locale? = nil) -> String {
        text(LocalizedStringResource("Switch to “\(itemTitle)”?", bundle: .atURL(Bundle.module.bundleURL)), locale)
    }

    func message(locale: Locale? = nil) -> String {
        let resource = recordedMinutes < 1
            ? LocalizedStringResource(
                "This session is under a minute. It will be recorded too.", bundle: .atURL(Bundle.module.bundleURL)
            )
            : LocalizedStringResource(
                "The \(recordedMinutes) minutes of this session will be recorded.", bundle: .atURL(Bundle.module.bundleURL)
            )
        return text(resource, locale)
    }

    private func text(_ resource: LocalizedStringResource, _ locale: Locale?) -> String {
        var resource = resource
        if let locale { resource.locale = locale }
        return String(localized: resource)
    }
}

/// The questions before a running or paused timer ends. Only one of them is open at a time.
@MainActor
@Observable
final class TimerQuestions {
    let recordedTime = RecordedTimeQuestion()
    fileprivate(set) var switching: TimerSwitchQuestion?
    fileprivate var isAskingToSwitch = false
    @ObservationIgnored fileprivate var start: () -> Void = {}

    /// Asks before `start` ends the running timer. After a long overrun only the question about its time opens.
    func askToSwitch(_ engine: PomodoroEngine, to target: TimerTarget, start: @escaping () -> Void) {
        guard engine.longOverrun() == nil else {
            recordedTime.ask(engine, then: start)
            return
        }
        switching = TimerSwitchQuestion(engine: engine, target: target)
        self.start = start
        isAskingToSwitch = true
    }
}

private struct TimerQuestionsModifier: ViewModifier {
    @Bindable var questions: TimerQuestions
    let engine: PomodoroEngine
    let isInFront: Bool

    func body(content: Content) -> some View {
        let presented = Binding { questions.isAskingToSwitch && isInFront } set: { questions.isAskingToSwitch = $0 }
        content
            .asksRecordedTime(questions.recordedTime, engine: engine, isActive: isInFront)
            .alert(
                Text(verbatim: questions.switching?.title() ?? ""), isPresented: presented, presenting: questions.switching
            ) { _ in
                Button(String(localized: "End and Start", bundle: .module)) { questions.start() }
                    #if os(macOS)
                    // An iPhone draws the default button with black text on the app's tint, which is hard to read.
                    .keyboardShortcut(.defaultAction)
                    #endif
                    .accessibilityIdentifier("timer-switch-confirm")
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                    .accessibilityIdentifier("timer-switch-cancel")
            } message: { question in
                Text(verbatim: question.message())
            }
    }
}

extension View {
    /// - Parameter isInFront: false while another view with the same questions covers this one.
    func asksTimerQuestions(_ questions: TimerQuestions, engine: PomodoroEngine, isInFront: Bool = true) -> some View {
        modifier(TimerQuestionsModifier(questions: questions, engine: engine, isInFront: isInFront))
    }
}
