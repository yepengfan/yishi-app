import SwiftUI

extension View {
    func confirmRepeatingTaskDeletion(isPresented: Binding<Bool>, delete: @escaping () -> Void) -> some View {
        confirmationDialog(
            Text("Are you sure you want to delete this task? This is a repeating task.", bundle: .module),
            isPresented: isPresented, titleVisibility: .visible
        ) {
            discardingButton(String(localized: "Delete", bundle: .module), action: delete)
                .accessibilityIdentifier("task-confirm-delete")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
    }
}

struct TaskNotesField: View {
    @ScaledMetric(relativeTo: .body) private var editorHeight = 64.0
    @Binding var notes: String
    var identifier = "task-detail-notes"

    var body: some View {
        let label = Text("Notes", bundle: .module)
        return ZStack(alignment: .topLeading) {
            TextEditor(text: $notes)
                .scrollContentBackground(.hidden)
                .lineSpacing(2)
                .padding(.horizontal, -5)
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier)
            if notes.isEmpty {
                label
                    .foregroundStyle(.tertiary)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .font(.body)
        .frame(height: editorHeight)
    }
}

/// The name of a reminder or repeat row in the task form. A row without a symbol lines up with the others.
struct TaskFormLabel: View {
    let title: Text
    var symbol: String?

    var body: some View {
        Label {
            title
        } icon: {
            Image(systemName: symbol ?? "repeat")
                .foregroundStyle(.secondary)
                .opacity(symbol == nil ? 0 : 1)
        }
        #if os(macOS)
        // A Mac form does not line up the titles behind symbols of different widths.
        .labelReservedIconWidth(16)
        #endif
    }
}

/// Packs native buttons at their intrinsic widths, wrapping at the available form width.
struct DurationChipLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = chipFrames(in: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (chip, frame) in zip(subviews, chipFrames(in: bounds.width, subviews: subviews)) {
            chip.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func chipFrames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var rowTop: CGFloat = 0
        var rowHeight: CGFloat = 0
        var nextX: CGFloat = 0
        return subviews.map { chip in
            let idealWidth = chip.sizeThatFits(.unspecified).width
            let size = chip.sizeThatFits(ProposedViewSize(width: min(idealWidth, width), height: nil))
            if nextX > 0, nextX + size.width > width {
                rowTop += rowHeight + spacing
                rowHeight = 0
                nextX = 0
            }
            let frame = CGRect(origin: CGPoint(x: nextX, y: rowTop), size: size)
            nextX = frame.maxX + spacing
            rowHeight = max(rowHeight, size.height)
            return frame
        }
    }
}
