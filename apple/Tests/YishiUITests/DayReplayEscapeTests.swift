#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import YishiCore
@testable import YishiUI

@MainActor
struct DayReplayEscapeTests {
    /// The sidebar list reads Space as the start of a search and takes the next Escape to end it.
    @Test("One Escape closes the replay while the sidebar has the focus", arguments: [nil, " "])
    func escapeClosesTheReplay(keyBefore: String?) async throws {
        let state = ReplayState()
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 900, height: 640), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SidebarAndReplay(replay: try replay(), state: state))
        defer { window.close() }
        try await settle(window)
        state.isOpen = true
        try await settle(window)
        #expect(state.isShown)
        let sidebar = try #require(window.contentView.flatMap(table))
        #expect(window.makeFirstResponder(sidebar))

        if let keyBefore { try press(keyBefore, code: 49, in: window) }
        try press("\u{1B}", code: 53, in: window)
        try await settle(window)
        #expect(!state.isOpen)
    }

    private func press(_ characters: String, code: UInt16, in window: NSWindow) throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ))
            NSApplication.shared.sendEvent(event)
        }
    }

    private func settle(_ window: NSWindow) async throws {
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
        }
    }

    private func table(in view: NSView) -> NSTableView? {
        view as? NSTableView ?? view.subviews.lazy.compactMap(table).first
    }

    private func replay() throws -> DayReplay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 20)))
        let session = FocusSession(
            taskID: UUID(), taskTitle: "Draft", startedAt: day.addingTimeInterval(36_000),
            endedAt: day.addingTimeInterval(37_500), plannedSeconds: 1500, actualSeconds: 1500, outcome: .completed
        )
        let schedule = ScheduleDay(
            day: day, now: day.addingTimeInterval(200_000), calendar: calendar, events: [], sessions: [session],
            activeSession: nil
        )
        return try #require(DayReplay(day: schedule, sleep: SleepSchedule(), calendar: calendar))
    }
}

@MainActor @Observable
private final class ReplayState {
    var isOpen = false
    var isShown = false
}

private struct SidebarAndReplay: View {
    let replay: DayReplay
    @Bindable var state: ReplayState
    @State private var row: String? = "Schedule"

    var body: some View {
        NavigationSplitView {
            List(["Schedule", "Tasks"], id: \.self, selection: $row) { Text(verbatim: $0) }
        } detail: {
            NavigationStack {
                Text(verbatim: "Schedule").navigationDestination(isPresented: $state.isOpen) {
                    DayReplayScreen(replay: replay, quadrants: [:]).onAppear { state.isShown = true }
                }
            }
        }
    }
}
#endif
