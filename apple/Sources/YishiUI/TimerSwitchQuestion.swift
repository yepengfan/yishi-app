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
///
/// A window has one of these for all of its pages. The view in front asks, so a sheet that covers the page
/// stays open under the question.
@MainActor
@Observable
final class TimerQuestions {
    let recordedTime = RecordedTimeQuestion()
    fileprivate(set) var switching: TimerSwitchQuestion?
    fileprivate var isAskingToSwitch = false
    @ObservationIgnored fileprivate var start: () -> Void = {}
    /// What covers the page, from back to front.
    private var covers: [UUID] = []

    func covered(by id: UUID) {
        if !covers.contains(id) { covers.append(id) }
    }

    func uncovered(by id: UUID) { covers.removeAll { $0 == id } }

    /// - Parameter cover: `nil` for the page itself.
    func isInFront(_ cover: UUID?) -> Bool { covers.last == cover }

    /// Asks how much time to record before `action` ends the timer.
    func askForTime(
        _ engine: PomodoroEngine, ending target: TimerTarget? = nil, namesTask: Bool = true, then action: @escaping () -> Void
    ) {
        isAskingToSwitch = false
        recordedTime.ask(engine, ending: target, namesTask: namesTask, then: action)
    }

    /// The timer can pass the 60 minutes while the question about switching is open.
    func confirmSwitch(_ engine: PomodoroEngine) { askForTime(engine, then: start) }

    /// Closes what is open without an answer, and the timer keeps running.
    func cancel() {
        isAskingToSwitch = false
        recordedTime.cancel()
    }

    /// Asks before `start` ends the running timer. After a long overrun only the question about its time opens.
    func askToSwitch(_ engine: PomodoroEngine, to target: TimerTarget, start: @escaping () -> Void) {
        guard engine.longOverrun() == nil else {
            askForTime(engine, then: start)
            return
        }
        switching = TimerSwitchQuestion(engine: engine, target: target)
        self.start = start
        isAskingToSwitch = true
    }
}

extension TimerQuestions? {
    /// A view on its own, without the app around it, has nobody to ask.
    @MainActor
    func askForTime(
        _ engine: PomodoroEngine, ending target: TimerTarget? = nil, namesTask: Bool = true, then action: @escaping () -> Void
    ) {
        if let self { self.askForTime(engine, ending: target, namesTask: namesTask, then: action) } else { action() }
    }
}

private struct CoverAsksTimerQuestions: ViewModifier {
    @Environment(TimerQuestions.self) private var questions: TimerQuestions?
    let engine: PomodoroEngine
    @State private var id = UUID()

    func body(content: Content) -> some View {
        if let questions {
            content
                .modifier(TimerQuestionsModifier(questions: questions, engine: engine, cover: id))
                .onAppear { questions.covered(by: id) }
                .onDisappear { questions.uncovered(by: id) }
        } else {
            content
        }
    }
}

private struct TimerQuestionsModifier: ViewModifier {
    @Bindable var questions: TimerQuestions
    let engine: PomodoroEngine
    let cover: UUID?

    func body(content: Content) -> some View {
        let isInFront = questions.isInFront(cover)
        let presented = Binding { questions.isAskingToSwitch && isInFront } set: { questions.isAskingToSwitch = $0 }
        content
            .modifier(RecordedTimeQuestionModifier(question: questions.recordedTime, engine: engine, isActive: isInFront))
            .alert(
                Text(verbatim: questions.switching?.title() ?? ""), isPresented: presented, presenting: questions.switching
            ) { _ in
                Button(String(localized: "End and Start", bundle: .module)) { questions.confirmSwitch(engine) }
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
    /// The page and everything it opens share `questions`.
    func asksTimerQuestions(_ questions: TimerQuestions, engine: PomodoroEngine) -> some View {
        modifier(TimerQuestionsModifier(questions: questions, engine: engine, cover: nil)).environment(questions)
    }

    /// For the content of a sheet or a full screen cover, which asks instead of the page below it.
    func asksTimerQuestionsOverPage(engine: PomodoroEngine) -> some View {
        modifier(CoverAsksTimerQuestions(engine: engine))
    }
}
