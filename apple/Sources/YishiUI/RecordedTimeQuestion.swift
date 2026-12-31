import SwiftUI
import YishiCore

/// Asks how much of a forgotten timer to record, before an action ends it.
///
/// Below 60 minutes of overrun the action runs at once.
@MainActor
@Observable
final class RecordedTimeQuestion {
    struct Request {
        let overrun: LongOverrun
        /// Away from the timer the question starts with the name of the running task.
        let namesTask: Bool
        let action: () -> Void

        var message: String {
            let planned = ScheduleFormatting.duration(overrun.session.plannedSeconds)
            let over = ScheduleFormatting.duration(overrun.overrunSeconds)
            guard namesTask else {
                return String(localized: "Planned \(planned), over by \(over)", bundle: .module)
            }
            return String(
                localized: "“\(Self.shortened(overrun.session.taskTitle))” - planned \(planned), over by \(over)", bundle: .module
            )
        }

        private static func shortened(_ title: String) -> String {
            title.count > 40 ? title.prefix(39).trimmingCharacters(in: .whitespaces) + "…" : title
        }
    }

    private(set) var request: Request?
    var isAsking = false
    var isChoosingEnd = false
    @ObservationIgnored private var chosenEnd: Date?
    /// The open question has to be gone before it opens with new numbers.
    private(set) var asksAgain = false

    /// Runs `action` after the answer, or at once if it does not end a long overrun.
    /// - Parameter target: the item that the action completes. `nil` when the action ends any running timer.
    func ask(
        _ engine: PomodoroEngine, ending target: TimerTarget? = nil, namesTask: Bool = true, then action: @escaping () -> Void
    ) {
        guard let overrun = engine.longOverrun(), target == nil || overrun.target == target else {
            action()
            return
        }
        request = Request(overrun: overrun, namesTask: namesTask, action: action)
        // A widget can ask again while the question or the end time is open. An open question keeps its old text,
        // so whatever is open closes first, and the question returns with the new numbers.
        if isChoosingEnd {
            isChoosingEnd = false
        } else if isAsking {
            asksAgain = true
            isAsking = false
        } else {
            isAsking = true
        }
    }

    func record(_ end: SessionEnd, in engine: PomodoroEngine) {
        guard let request else { return }
        self.request = nil
        engine.record(request.overrun, ending: end, then: request.action)
    }

    func cancel() {
        request = nil
        asksAgain = false
        isAsking = false
        isChoosingEnd = false
    }

    func choose(_ end: Date) {
        chosenEnd = end
        isChoosingEnd = false
    }

    func questionClosed() {
        guard asksAgain else { return }
        asksAgain = false
        isAsking = request != nil
    }

    /// Leaving the end time without a choice returns to the question.
    func endTimeClosed(in engine: PomodoroEngine) {
        if let end = chosenEnd {
            chosenEnd = nil
            record(.at(end), in: engine)
        } else if request != nil {
            isAsking = true
        }
    }

    /// The timer can end elsewhere while the question is open, for example in the menu bar.
    func timerChanged(to id: UUID?) {
        if let request, request.overrun.id != id { cancel() }
    }
}

struct RecordedTimeQuestionModifier: ViewModifier {
    @Bindable var question: RecordedTimeQuestion
    let engine: PomodoroEngine
    let isActive: Bool

    func body(content: Content) -> some View {
        asked(content)
            .sheet(isPresented: active($question.isChoosingEnd), onDismiss: endTimeClosed) {
                if let request = question.request {
                    SessionEndSheet(overrun: request.overrun) { question.choose($0) }
                        .tint(YishiPalette.focus)
                }
            }
            .task(id: question.asksAgain) {
                guard question.asksAgain else { return }
                // The system does not report when it has removed a question. Opened too early, it shows the old text.
                try? await Task.sleep(for: .milliseconds(600))
                question.questionClosed()
            }
            .onChange(of: engine.activeSession?.sessionID) { _, id in question.timerChanged(to: id) }
    }

    private func endTimeClosed() { question.endTimeClosed(in: engine) }

    private func active(_ binding: Binding<Bool>) -> Binding<Bool> {
        Binding { isActive && binding.wrappedValue } set: { if isActive { binding.wrappedValue = $0 } }
    }

    @ViewBuilder
    private func asked(_ content: Content) -> some View {
        let title = Text("How much time to record?", bundle: .module)
        let presented = active($question.isAsking)
        #if os(macOS)
        // An alert shows only three buttons on the Mac and drops Cancel without a word.
        content.confirmationDialog(
            title, isPresented: presented, titleVisibility: .visible, presenting: question.request, actions: buttons,
            message: message
        )
        #else
        // Inside a tint the system draws the main button with black text, which is hard to read.
        content
            .tint(YishiPalette.focus)
            .alert(title, isPresented: presented, presenting: question.request, actions: buttons, message: message)
            .tint(nil as Color?)
        #endif
    }

    private func message(_ request: RecordedTimeQuestion.Request) -> Text { Text(verbatim: request.message) }

    @ViewBuilder
    private func buttons(_ request: RecordedTimeQuestion.Request) -> some View {
        let session = request.overrun.session
        let planned = ScheduleFormatting.duration(session.plannedSeconds)
        let all = ScheduleFormatting.duration(session.actualSeconds)
        Button(String(localized: "Only Record \(planned)", bundle: .module)) { question.record(.planned, in: engine) }
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("record-planned")
        Button(String(localized: "Record \(all)", bundle: .module)) { question.record(.recorded, in: engine) }
            .accessibilityIdentifier("record-all")
        Button(String(localized: "Choose End Time…", bundle: .module)) { question.isChoosingEnd = true }
            .accessibilityIdentifier("record-choose-end")
        Button(String(localized: "Cancel", bundle: .module), role: .cancel) { question.cancel() }
            .accessibilityIdentifier("record-cancel")
    }
}
