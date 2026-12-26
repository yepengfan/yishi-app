#if os(macOS)
import AppKit
#endif
import Combine
import Foundation
import SwiftUI
import Testing
@testable import YishiUI

@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct CalendarChangeTests {
    /// SwiftUI runs an `onReceive` action on the main thread even when the publisher sent off it, and only logs a
    /// warning. So this subscribes in place of SwiftUI and checks the thread the publisher itself sends on.
    @Test(arguments: [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange])
    func aChangePostedInTheBackgroundArrivesOnTheMainThread(name: Notification.Name) async {
        let (threads, continuation) = AsyncStream.makeStream(of: Bool.self)
        let subscription = CalendarChange.publisher
            .filter { @Sendable in $0.name == name }
            .sink { @Sendable _ in continuation.yield(Thread.isMainThread) }
        DispatchQueue.global().async { NotificationCenter.default.post(name: name, object: nil) }
        var iterator = threads.makeAsyncIterator()
        #expect(await iterator.next() == true)
        subscription.cancel()
    }

    #if os(macOS)
    /// The change waits for the main thread, and the view can update in that time.
    @Test func aViewThatUpdatesBeforeTheChangeArrivesStillReceivesIt() async throws {
        let host = NSHostingView(rootView: Listener(update: 0) {})
        var received = 0
        let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.rootView = Listener(update: 1) { received += 1 }
        try await Task.sleep(for: .seconds(0.2))

        postDayChangeInTheBackground()
        host.rootView = Listener(update: 2) { received += 1 }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(0.5))
        #expect(received == 1)
    }

    private func postDayChangeInTheBackground() {
        let posted = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
            posted.signal()
        }
        posted.wait()
    }

    private struct Listener: View {
        let update: Int
        let onChange: () -> Void

        var body: some View {
            Text(verbatim: "\(update)").onReceive(CalendarChange.publisher) { _ in onChange() }
        }
    }
    #endif
}
