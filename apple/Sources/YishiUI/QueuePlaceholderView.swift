import SwiftUI

/// Minimal Apple-native placeholder for upcoming priority and time-budget queues.
public struct QueuePlaceholderView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView(
            "Queues",
            systemImage: "line.3.horizontal.decrease",
            description: Text("Priority queues with daily and weekly focus budgets will appear here.")
        )
        .navigationTitle("Queue")
    }
}
