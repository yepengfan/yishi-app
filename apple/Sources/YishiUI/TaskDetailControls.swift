import SwiftUI

extension View {
    func confirmRepeatingTaskDeletion(isPresented: Binding<Bool>, delete: @escaping () -> Void) -> some View {
        confirmationDialog(
            Text("Are you sure you want to delete this task? This is a repeating task.", bundle: .module),
            isPresented: isPresented, titleVisibility: .visible
        ) {
            Button(String(localized: "Delete", bundle: .module), role: .destructive, action: delete)
                .accessibilityIdentifier("task-confirm-delete")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        }
    }
}

struct TaskNotesField: View {
    @ScaledMetric(relativeTo: .body) private var editorHeight = 64.0
    @Binding var notes: String

    var body: some View {
        let label = Text("Notes", bundle: .module)
        return ZStack(alignment: .topLeading) {
            TextEditor(text: $notes)
                .scrollContentBackground(.hidden)
                .lineSpacing(2)
                .padding(.horizontal, -5)
                .accessibilityLabel(label)
                .accessibilityIdentifier("task-detail-notes")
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
