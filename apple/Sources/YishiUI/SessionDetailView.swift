import SwiftUI
import YishiCore

/// A new end for the session whose details are open. It is saved once, when the details close.
struct SessionDraft: Equatable {
    let id: UUID
    var end: SessionEnd
}

/// The details of a recorded session. Only its end can change.
struct SessionDetailView: View {
    @Environment(\.calendar) private var calendar
    let engine: PomodoroEngine
    /// The record as it is stored.
    let session: FocusSession
    @Binding var draft: SessionDraft?
    let onOpenTask: (UUID) -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    private var shown: FocusSession { draft?.id == session.id ? session.ending(draft?.end ?? .recorded) : session }
    private var task: TaskItem? { engine.tasks.first { $0.id == session.taskID } }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            SessionHeader(title: Text("Timed Session", bundle: .module)) {
                Button(action: onClose) {
                    // The accent color is hard to read on the dark popover.
                    Text("Done", bundle: .module).foregroundStyle(Color.primary)
                }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("schedule-detail-done")
            }
            form
        }
        .frame(width: 300)
        #else
        form
        #endif
    }

    private var form: some View {
        FittedForm {
            Section {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: task?.title ?? session.taskTitle)
                        .font(.headline)
                        .accessibilityIdentifier("schedule-focus-detail")
                    Text(ScheduleDetailView.label(for: ScheduleDay.recordedStatus(shown)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                SessionTimeRow.start(session, end: session.endedAt, calendar: calendar)
                if let range = engine.sessionEndRange(session.id) {
                    SessionEndPicker(start: session.startedAt, range: range, end: Binding {
                        shown.endedAt
                    } set: { end in
                        draft = SessionDraft(id: session.id, end: .at(end))
                    })
                } else {
                    SessionTimeRow(title: "End", value: FocusText.time(session.endedAt, calendar: calendar))
                }
                SessionTimeRow.length(shown)
                    .accessibilityIdentifier("session-length")
            }
            Section {
                if shown.ranPastPlan {
                    row(Text("Set to the Planned \(ScheduleFormatting.duration(session.plannedSeconds))", bundle: .module)) {
                        draft = SessionDraft(id: session.id, end: .planned)
                    }
                    .foregroundStyle(YishiPalette.focus)
                    .accessibilityIdentifier("session-set-planned")
                }
                if let task {
                    row(Text("Open Task", bundle: .module)) { onOpenTask(task.id) }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("schedule-open-task")
                }
                row(Text("Delete This Session", bundle: .module), role: .destructive, action: onDelete)
                    #if os(macOS)
                    .foregroundStyle(YishiPalette.destructive)
                    #endif
                    .accessibilityIdentifier("session-delete")
            }
        }
    }

    private func row(_ title: Text, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            title.multilineTextAlignment(.center).frame(maxWidth: .infinity).contentShape(.rect)
        }
        // The text is centered, but the lines between the rows have the full width.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        #if os(macOS)
        .buttonStyle(.plain)
        #endif
    }
}

/// Saves the draft of the open details when they close, and before the app can be stopped.
struct SavesSessionDraft: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let engine: PomodoroEngine
    let state: ScheduleScreenState

    private var openSession: UUID? {
        if case .focus(let block) = state.detail { block.id } else { nil }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: openSession) { _, _ in save() }
            // Another device can delete the session while its details are open.
            .onChange(of: openSession.map(exists)) { _, exists in
                if exists == false { state.closeDetail() }
            }
            .onDisappear(perform: save)
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
            #else
            .onChange(of: scenePhase) { _, phase in if phase == .background { save() } }
            #endif
    }

    private func exists(_ id: UUID) -> Bool {
        engine.activeSession?.sessionID == id || engine.sessions.contains { $0.id == id }
    }

    private func save() {
        withAnimation(.easeInOut(duration: 0.2)) { state.saveSessionDraft(in: engine) }
    }
}
