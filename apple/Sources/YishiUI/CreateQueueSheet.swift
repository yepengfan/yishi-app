import SwiftUI
import YishiCore

/// Native sheet for creating a new themed Budgeted Queue with Weekly/Daily cadence conversion.
public struct CreateQueueSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var engine: PomodoroEngine
    private let onCreated: ((UUID) -> Void)?

    @State private var name: String = ""
    @State private var isDaily: Bool = false
    @State private var targetMinutes: Int = 180
    @State private var accent: QueueAccentToken = .terracotta
    @State private var firstItemTitle: String = ""

    public init(
        engine: PomodoroEngine,
        onCreated: ((UUID) -> Void)? = nil
    ) {
        self.engine = engine
        self.onCreated = onCreated
    }

    private var cadence: BudgetCadence {
        isDaily ? .daily(targetMinutes: targetMinutes) : .weekly(targetMinutes: targetMinutes)
    }

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Queue name and color", bundle: .module)) {
                    TextField(
                        String(localized: "Queue Name", bundle: .module),
                        text: $name,
                        prompt: Text("For example, Reading or Language Practice", bundle: .module)
                    )
                    .labelsHidden()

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
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Picker(String(localized: "Budget period", bundle: .module), selection: $isDaily) {
                        Text("Weekly", bundle: .module).tag(false)
                        Text("Daily", bundle: .module).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isDaily) { _, newIsDaily in
                        let previous: BudgetCadence = newIsDaily
                            ? .weekly(targetMinutes: targetMinutes)
                            : .daily(targetMinutes: targetMinutes)
                        targetMinutes = previous.converted(toDaily: newIsDaily).targetMinutes
                    }

                    let step = isDaily ? 5 : 15
                    let range = isDaily
                        ? 10...BudgetCadence.maxDailyMinutes
                        : 30...BudgetCadence.maxWeeklyMinutes
                    Stepper(value: $targetMinutes, in: range, step: step) {
                        HStack {
                            Text(isDaily
                                ? String(localized: "Daily target", bundle: .module)
                                : String(localized: "Weekly target", bundle: .module))
                            Spacer()
                            Text(QueueFormatting.compactMinutes(targetMinutes))
                                .font(.body.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                    }
                } header: {
                    Text("Time budget", bundle: .module)
                } footer: {
                    Text(
                        String(
                            localized: "\(QueueFormatting.cadencePillText(cadence)) · \(QueueFormatting.cadenceConversionHint(for: cadence))",
                            bundle: .module
                        )
                    )
                    .monospacedDigit()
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
                            firstItemTitle: firstItemTitle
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
