import Foundation
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
@Suite("Details of a recorded session")
struct SessionDraftTests {
    private let start = Date(timeIntervalSince1970: 1_800_018_023)
    private let clock: ManualFocusClock
    private let store = InMemoryFocusStore()
    private let engine: PomodoroEngine
    private let state = ScheduleScreenState(calendarController: nil)

    init() throws {
        clock = ManualFocusClock(initialDate: start)
        engine = PomodoroEngine(clock: clock, store: store, settings: FocusSettings(focusMinutes: 50, endBehavior: .keepCounting))
        let task = try #require(engine.addTask(title: "Report"))
        engine.startTimer(for: .task(task.id))
        clock.advance(by: 225 * 60)
        engine.stopFocusSession()
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func day() throws -> ScheduleDay {
        let bounds = try #require(calendar.dateInterval(of: .day, for: clock.now()))
        return state.projection(bounds, now: clock.now(), calendar: calendar, engine: engine)
    }

    @Test func theDayShowsTheDraftAndOneSaveKeepsIt() throws {
        let id = try #require(engine.sessions.first?.id)
        state.sessionDraft = SessionDraft(id: id, end: .at(start.addingTimeInterval(3600)))
        state.sessionDraft = SessionDraft(id: id, end: .planned)
        #expect(try day().spentSeconds == 3000)
        #expect(engine.sessions.first?.actualSeconds == 13_500)
        state.saveSessionDraft(in: engine)
        #expect(state.sessionDraft == nil)
        #expect(try day().spentSeconds == 3000)
        engine.undoSessionChange()
        #expect(engine.sessions.first?.actualSeconds == 13_500)
    }

    @Test func closingWithoutAChangeKeepsAnEditThatArrivedMeanwhile() throws {
        let session = try #require(engine.sessions.first)
        state.detail = .focus(try #require(try day().focus.first))
        var remote = try #require(try store.load())
        remote.sessions = [session.ending(.at(start.addingTimeInterval(1200)))]
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(try day().spentSeconds == 1200)
        state.saveSessionDraft(in: engine)
        #expect(engine.sessions.first?.actualSeconds == 1200)
        #expect(engine.pendingSessionChange == nil)
    }

    @Test func aChosenEndReplacesAnEditThatArrivedMeanwhile() throws {
        let session = try #require(engine.sessions.first)
        state.sessionDraft = SessionDraft(id: session.id, end: .at(start.addingTimeInterval(3600)))
        var remote = try #require(try store.load())
        remote.sessions = [session.ending(.at(start.addingTimeInterval(1200)))]
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(try day().spentSeconds == 3600)
        state.saveSessionDraft(in: engine)
        #expect(engine.sessions.first?.actualSeconds == 3600)
        #expect(engine.sessions.first?.outcome == .completed)
        engine.undoSessionChange()
        #expect(engine.sessions.first?.actualSeconds == 1200)
    }

    @Test func aSessionDeletedMeanwhileIsNotBroughtBack() throws {
        let session = try #require(engine.sessions.first)
        state.sessionDraft = SessionDraft(id: session.id, end: .planned)
        var remote = try #require(try store.load())
        remote.sessions = []
        try store.save(remote)
        try engine.reloadStoredEntities()
        #expect(try day().focus.isEmpty)
        state.saveSessionDraft(in: engine)
        #expect(engine.sessions.isEmpty)
    }

    @Test func aPickedMinuteGivesWholeMinutes() {
        let range = start.addingTimeInterval(60)...start.addingTimeInterval(13_500)
        let minute = start.addingTimeInterval(-23)
        func end(_ minutes: Double) -> TimeInterval {
            SessionEndPicker.end(picked: minute.addingTimeInterval(minutes * 60), start: start, range: range)
                .timeIntervalSince(start) / 60
        }
        #expect(end(105) == 105)
        #expect(end(0) == 1)
        #expect(end(1) == 1)
        #expect(end(400) == 225)
    }

    @Test func theQuestionRunsTheActionOnceWithTheChosenTime() throws {
        let question = RecordedTimeQuestion()
        var runs = 0
        question.ask(engine) { runs += 1 }
        #expect(runs == 1)
        #expect(!question.isAsking)

        engine.startFocus()
        clock.advance(by: 225 * 60)
        question.ask(engine, ending: .task(UUID())) { runs += 1 }
        #expect(runs == 2)
        question.ask(engine) { runs += 1; engine.stopFocusSession() }
        #expect(question.isAsking)
        #expect(runs == 2)
        question.isChoosingEnd = true
        question.isAsking = false
        question.endTimeClosed(in: engine)
        #expect(question.isAsking)
        question.choose(start.addingTimeInterval(13_500 + 2400))
        question.endTimeClosed(in: engine)
        #expect(runs == 3)
        #expect(engine.sessions.last?.actualSeconds == 2400)
        #expect(engine.sessions.last?.outcome == .interrupted)
    }

    @Test func theQuestionClosesWhenTheTimerEndsElsewhere() {
        engine.startFocus()
        clock.advance(by: 225 * 60)
        let question = RecordedTimeQuestion()
        question.ask(engine) { Issue.record("The action must not run.") }
        question.timerChanged(to: engine.activeSession?.sessionID)
        #expect(question.isAsking)
        engine.stopFocusSession()
        question.timerChanged(to: nil)
        #expect(!question.isAsking)
        question.record(.planned, in: engine)
    }

    @Test func onlyTheViewInFrontAsks() {
        let questions = TimerQuestions()
        let timer = UUID(), sheet = UUID()
        #expect(questions.isInFront(nil))
        questions.covered(by: timer)
        questions.covered(by: sheet)
        questions.covered(by: timer)
        #expect(questions.isInFront(sheet))
        #expect(!questions.isInFront(timer) && !questions.isInFront(nil))
        questions.uncovered(by: timer)
        #expect(questions.isInFront(sheet))
        questions.uncovered(by: sheet)
        #expect(questions.isInFront(nil))
    }

    @Test func aNewPressReplacesTheOpenQuestion() throws {
        engine.startFocus()
        clock.advance(by: 125 * 60)
        let questions = TimerQuestions()
        questions.askForTime(engine) { Issue.record("The first action must not run.") }
        let first = try #require(questions.recordedTime.request)
        clock.advance(by: 3600)
        questions.recordedTime.isAsking = false
        questions.recordedTime.isChoosingEnd = true
        questions.askForTime(engine) { engine.stopFocusSession() }
        #expect(!questions.recordedTime.isChoosingEnd)
        questions.recordedTime.endTimeClosed(in: engine)
        #expect(questions.recordedTime.isAsking)
        let second = try #require(questions.recordedTime.request)
        #expect(second.overrun.overrunSeconds == first.overrun.overrunSeconds + 3600)

        // The system does not change the text of an open question, so it closes and opens again.
        clock.advance(by: 3600)
        questions.askForTime(engine) { engine.stopFocusSession() }
        #expect(!questions.recordedTime.isAsking)
        questions.recordedTime.questionClosed()
        #expect(questions.recordedTime.isAsking)
        let third = try #require(questions.recordedTime.request)
        #expect(third.overrun.overrunSeconds == second.overrun.overrunSeconds + 3600)
        questions.recordedTime.isAsking = false
        questions.recordedTime.questionClosed()
        #expect(!questions.recordedTime.isAsking)
        questions.recordedTime.record(.recorded, in: engine)
        #expect(engine.sessions.last?.actualSeconds == third.overrun.session.actualSeconds)
    }

    @Test func aLateAnswerToTheSwitchQuestionStillAsksForTheTime() throws {
        let other = try #require(engine.addTask(title: "Other", select: false))
        engine.startFocus()
        clock.advance(by: 80 * 60)
        let questions = TimerQuestions()
        var runs = 0
        questions.askToSwitch(engine, to: .task(other.id)) { runs += 1 }
        #expect(questions.switching != nil && questions.recordedTime.request == nil)
        questions.confirmSwitch(engine)
        #expect(runs == 1)

        questions.askToSwitch(engine, to: .task(other.id)) { runs += 1 }
        clock.advance(by: 35 * 60)
        questions.confirmSwitch(engine)
        #expect(runs == 1)
        let request = try #require(questions.recordedTime.request)
        #expect(request.overrun.overrunSeconds == 65 * 60)
        questions.recordedTime.record(.planned, in: engine)
        #expect(runs == 2)
    }

    @Test func closingThePanelDropsTheQuestion() {
        engine.startFocus()
        clock.advance(by: 125 * 60)
        let questions = TimerQuestions()
        questions.askForTime(engine) { Issue.record("The action must not run.") }
        questions.recordedTime.isAsking = false
        questions.recordedTime.isChoosingEnd = true
        questions.cancel()
        #expect(!questions.recordedTime.isChoosingEnd)
        questions.recordedTime.endTimeClosed(in: engine)
        #expect(!questions.recordedTime.isAsking)
        #expect(engine.activeSession != nil)
    }

    @Test func aLongTaskNameLeavesRoomForTheNumbers() throws {
        let title = String(repeating: "Quarterly report ", count: 12)
        let session = FocusSession(
            taskID: UUID(), taskTitle: title, startedAt: start, endedAt: start.addingTimeInterval(13_500),
            plannedSeconds: 3000, actualSeconds: 13_500, outcome: .completed
        )
        let overrun = LongOverrun(target: .task(session.taskID), session: session)
        let message = RecordedTimeQuestion.Request(overrun: overrun, namesTask: true) {}.message
        #expect(message.count < 100)
        #expect(message.contains("…"))
    }
}
