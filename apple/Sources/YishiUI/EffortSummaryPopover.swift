import SwiftUI
import YishiCore

/// Shows the effort summary of the timer page's task.
///
/// Takes no time from the page, so the page's one-second redraw leaves the popover alone. A popover that is redrawn with
/// the first tick after Start makes SwiftUI set the page's zoom transition again, which cancels a swipe that is
/// closing the page.
struct EffortPopover: ViewModifier {
    let engine: PomodoroEngine
    let task: TaskItem
    let overrideNow: Date?
    @Binding var isPresented: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var summary: EffortSummaryPopover {
        let now = overrideNow ?? engine.currentDate
        return EffortSummaryPopover(
            task: task,
            completedCount: engine.effortPips(for: task, at: now).count { $0.kind == .completed },
            actualMinutes: engine.actualMinutes(for: task.id, includingActiveAt: now)
        )
    }

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented, arrowEdge: .bottom) {
            // The system shows the popover as a sheet where the width is compact.
            if horizontalSizeClass == .compact {
                FittedEffortSheet {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in summary.lineLimit(nil) }
                }
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { _ in summary.lineLimit(2) }
            }
        }
    }
}

/// Makes the sheet as high as the summary, so a short swipe down closes it from anywhere. A summary that is higher
/// than the screen scrolls.
private struct FittedEffortSheet<Summary: View>: View {
    @ViewBuilder let summary: Summary
    @State private var height: CGFloat = 120

    var body: some View {
        ScrollView {
            summary
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.top, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

struct EffortSummaryPopover: View {
    let task: TaskItem
    let completedCount: Int
    let actualMinutes: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
                .font(.headline)

            // Large text puts the numbers below each other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { numbers }
                VStack(alignment: .leading, spacing: 8) { numbers }
            }
        }
        .padding(14)
        .frame(minWidth: 220, alignment: .leading)
    }

    @ViewBuilder
    private var numbers: some View {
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
