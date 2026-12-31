import SwiftUI
import YishiCore

/// Native sheet for creating a new themed Budgeted Queue with an optional time budget.
public struct CreateQueueSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var engine: PomodoroEngine
    private let onCreated: ((UUID) -> Void)?

    @State private var name: String = ""
    @State private var cadence: BudgetCadence = .weekly(targetMinutes: 180)
    @State private var hasBudget = true
    @State private var accent: QueueAccentToken = .terracotta
    @State private var firstItemTitle: String = ""

    public init(
        engine: PomodoroEngine,
        onCreated: ((UUID) -> Void)? = nil
    ) {
        self.engine = engine
        self.onCreated = onCreated
    }

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Queue name and color", bundle: .module)) {
                    QueueNameAndColorRows(name: $name, accent: $accent)
                }

                Section {
                    QueueBudgetControls(cadence: cadence, hasBudget: hasBudget) { cadence, hasBudget in
                        self.cadence = cadence
                        self.hasBudget = hasBudget
                    }
                } header: {
                    Text("Time budget", bundle: .module)
                } footer: {
                    QueueBudgetFooter(cadence: cadence, hasBudget: hasBudget)
                }

                Section(String(localized: "First item (optional)", bundle: .module)) {
                    TextField(
                        String(localized: "First Item", bundle: .module),
                        text: $firstItemTitle,
                        prompt: Text("Enter your first item", bundle: .module)
                    )
                    .labelsHidden()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(String(localized: "New Queue", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Create", bundle: .module)) {
                        if let created = engine.addQueue(
                            name: name,
                            cadence: cadence,
                            accent: accent,
                            firstItemTitle: firstItemTitle,
                            hasBudget: hasBudget
                        ) {
                            onCreated?(created.id)
                            dismiss()
                        }
                    }
                    .disabled(!canSubmit)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 460, minHeight: 380)
        #endif
    }
}

/// The name and the color of a queue, for a new one and in its settings.
struct QueueNameAndColorRows: View {
    @Binding var name: String
    @Binding var accent: QueueAccentToken

    var body: some View {
        TextField(
            String(localized: "Queue Name", bundle: .module),
            text: $name,
            prompt: Text("For example, Reading or Language Practice", bundle: .module)
        )
        .labelsHidden()
        .accessibilityIdentifier("queue-name")

        HStack(spacing: 14) {
            Text("Color", bundle: .module)
                .foregroundStyle(.secondary)
            Spacer()
            ForEach(QueueAccentToken.allCases) { token in
                Button {
                    accent = token
                } label: {
                    Circle()
                        .fill(YishiPalette.queueAccent(for: token))
                        .frame(width: 22, height: 22)
                        .overlay {
                            if accent == token {
                                Circle()
                                    .strokeBorder(Color.primary, lineWidth: 2)
                                    .padding(-3)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(QueueFormatting.accentName(for: token))
                .accessibilityAddTraits(accent == token ? .isSelected : [])
                .accessibilityIdentifier("queue-color-\(token.rawValue)")
            }
        }
        .padding(.vertical, 2)
    }
}
