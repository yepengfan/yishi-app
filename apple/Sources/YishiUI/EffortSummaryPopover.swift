import SwiftUI
import YishiCore

struct EffortSummaryPopover: View {
    let task: TaskItem
    let completedCount: Int
    let actualMinutes: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
                .font(.headline)
                .lineLimit(2)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Actual", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(FocusText.compactMinutes(Int(actualMinutes.rounded())))
                        .font(.title3.weight(.medium).monospacedDigit())
                }

                if let estimatedMinutes = task.estimatedMinutes {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Estimate", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("About \(FocusText.compactMinutes(estimatedMinutes))", bundle: .module)
                            .font(.title3.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sessions", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(completedCount, format: .number)
                        .font(.title3.weight(.medium).monospacedDigit())
                }
            }
        }
        .padding(14)
        .frame(minWidth: 220, alignment: .leading)
    }
}
