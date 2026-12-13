#if DEBUG && os(macOS)
import SwiftUI
import UserNotifications

/// Exposes the test app's delivered records to its macOS UI test runner.
public struct TaskReminderDeliveryProbe: View {
    @Environment(TaskReminderCoordinator.self) private var reminders: TaskReminderCoordinator?
    @State private var delivered: [UNNotificationRequest] = []
    @State private var categories: Set<UNNotificationCategory> = []

    public init() {}

    public var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: "\(delivered.count)").accessibilityIdentifier("delivered-reminder-count")
            if let first = delivered.first {
                Text(verbatim: first.content.title).accessibilityIdentifier("delivered-reminder-title")
                Text(verbatim: first.content.body).accessibilityIdentifier("delivered-reminder-body")
                Button {
                    reminders?.respondToDeliveredTaskReminder(first)
                } label: {
                    Image(systemName: "arrow.up.forward")
                }
                .accessibilityIdentifier("open-delivered-reminder")
                let category = categories.first { $0.identifier == first.content.categoryIdentifier }
                ForEach(category?.actions ?? [], id: \.identifier) { action in
                    Button(action.title) {
                        reminders?.respondToDeliveredTaskReminder(first, action: action.identifier)
                    }
                    .accessibilityIdentifier("delivered-reminder-\(action.identifier)")
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: .rect(cornerRadius: 8))
        .task {
            guard let reminders else { return }
            categories = await reminders.taskReminderCategories()
            while !Task.isCancelled {
                let latest = await reminders.deliveredTaskReminders()
                if latest.map(\.identifier) != delivered.map(\.identifier) { delivered = latest }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
}
#endif
