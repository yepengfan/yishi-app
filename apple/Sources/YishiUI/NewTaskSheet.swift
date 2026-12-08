import SwiftUI
import YishiCore

/// Minimal single-field sheet for creating a task with optional estimated Pomodoros.
public struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var hasEstimate: Bool = false
    @State private var estimatedPomodoros: Int = 2
    @FocusState private var titleFocused: Bool

    private let onCreate: (String, Int?) -> Void

    public init(onCreate: @escaping (String, Int?) -> Void) {
        self.onCreate = onCreate
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Task title", text: $title)
                        .focused($titleFocused)
                        .onSubmit(submit)
                }

                Section {
                    Toggle("Estimate Pomodoros", isOn: $hasEstimate)

                    if hasEstimate {
                        Stepper(value: $estimatedPomodoros, in: 1...12) {
                            HStack {
                                Text("\(estimatedPomodoros)")
                                    .monospacedDigit()
                                Text(estimatedPomodoros == 1 ? "Pomodoro" : "Pomodoros")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("~\(estimatedPomodoros * TaskItem.standardPomodoroMinutes)m")
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Task")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: submit)
                        .disabled(trimmedTitle.isEmpty)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                titleFocused = true
            }
        }
        #if os(macOS)
        .frame(minWidth: 340, minHeight: 220)
        #endif
    }

    private func submit() {
        guard !trimmedTitle.isEmpty else { return }
        onCreate(trimmedTitle, hasEstimate ? estimatedPomodoros : nil)
        dismiss()
    }
}
