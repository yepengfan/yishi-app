#if DEBUG && os(macOS)
import SwiftUI
import UserNotifications

/// Exposes the test app's delivered records to its macOS UI test runner.
public struct TaskReminderDeliveryProbe: View {
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?
    @State private var delivered: [UNNotificationRequest] = []

    public init() {}

    public var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: "\(delivered.count)").accessibilityIdentifier("delivered-reminder-count")
            if let first = delivered.first {
                Text(verbatim: first.content.title).accessibilityIdentifier("delivered-reminder-title")
                Text(verbatim: first.content.body).accessibilityIdentifier("delivered-reminder-body")
                Button {
                    reminders?.openDeliveredTaskReminder(first)
                } label: {
                    Image(systemName: "arrow.up.forward")
                }
                .accessibilityIdentifier("open-delivered-reminder")
            }
        }
        .padding(8)
        .background(.regularMaterial, in: .rect(cornerRadius: 8))
        .task {
            guard let reminders else { return }
            while !Task.isCancelled {
                delivered = await reminders.deliveredTaskReminders()
                if !delivered.isEmpty { return }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
}
#endif
