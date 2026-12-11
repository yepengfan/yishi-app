import SwiftUI
import YishiCore

struct QueueItemSelection: Identifiable {
    let queueID: UUID
    let item: QueueItem
    var id: UUID { item.id }
}

struct QueueItemEditor: View {
    let engine: PomodoroEngine
    let selection: QueueItemSelection
    let embedded: Bool
    let onClose: () -> Void
    @State private var title: String
    @State private var notes: String

    init(engine: PomodoroEngine, selection: QueueItemSelection, embedded: Bool, onClose: @escaping () -> Void) {
        self.engine = engine
        self.selection = selection
        self.embedded = embedded
        self.onClose = onClose
        _title = State(initialValue: selection.item.title)
        _notes = State(initialValue: selection.item.notes ?? "")
    }

    var body: some View {
        if embedded {
            form
        } else {
            NavigationStack {
                form
                    .navigationTitle(String(localized: "Queue Item Details", bundle: .module))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { cancel }
                        ToolbarItem(placement: .confirmationAction) { save }
                    }
            }
        }
    }

    private var form: some View {
        Form {
            Section {
                TextField(String(localized: "Title", bundle: .module), text: $title)
                TextField(String(localized: "Notes", bundle: .module), text: $notes, axis: .vertical)
                    .lineLimit(3...8)
            }
            if embedded {
                Section {
                    HStack {
                        cancel
                        Spacer()
                        save.buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var cancel: some View {
        Button(String(localized: "Cancel", bundle: .module), action: onClose)
    }

    private var save: some View {
        Button(String(localized: "Save", bundle: .module)) {
            engine.updateQueueItem(selection.item.id, in: selection.queueID, title: title, notes: notes)
            onClose()
        }
        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .keyboardShortcut(.defaultAction)
    }
}
