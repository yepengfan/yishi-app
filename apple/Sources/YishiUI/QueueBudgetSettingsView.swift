import SwiftUI
import YishiCore

struct QueueBudgetSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var engine: PomodoroEngine
    let queueID: UUID
    /// The sheet on iPhone deletes the queue from its own menu.
    let offersDeletion: Bool
    @State private var name: String
    @State private var showingDeleteConfirm = false

    init(engine: PomodoroEngine, queueID: UUID, offersDeletion: Bool) {
        self.engine = engine
        self.queueID = queueID
        self.offersDeletion = offersDeletion
        _name = State(initialValue: engine.queues.first { $0.id == queueID }?.name ?? "")
    }

    private var savedName: String? { engine.queues.first { $0.id == queueID }?.name }

    var body: some View {
        NavigationStack {
            Form {
                if let queue = engine.queues.first(where: { $0.id == queueID }) {
                    Section {
                        QueueNameAndColorRows(name: $name, accent: accent(of: queue))
                            .onSubmit(saveName)
                            .submitLabel(.done)
                    }
                    Section {
                        QueueBudgetControls(engine: engine, queue: queue)
                    } footer: {
                        QueueBudgetFooter(cadence: queue.cadence, hasBudget: queue.hasBudget)
                    }
                    if offersDeletion && engine.activeSession?.queueID != queueID {
                        Section {
                            Button(String(localized: "Delete Queue", bundle: .module), role: .destructive) {
                                showingDeleteConfirm = true
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(String(localized: "Queue Settings", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: donePlacement) {
                    Button(String(localized: "Done", bundle: .module)) {
                        saveName()
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                String(localized: "Delete this queue?", bundle: .module),
                isPresented: $showingDeleteConfirm,
                titleVisibility: .visible
            ) {
                discardingButton(String(localized: "Delete Queue", bundle: .module)) {
                    dismiss()
                    engine.deleteQueue(queueID)
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            }
        }
        // A new name from another device shows, unless this one is being edited.
        .onChange(of: savedName) { old, new in
            if let new, name == old { name = new }
        }
        .onDisappear(perform: saveName)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(minWidth: 360)
        #endif
    }

    private func accent(of queue: BudgetedQueue) -> Binding<QueueAccentToken> {
        Binding { queue.accent } set: { engine.updateQueue(queueID, accent: $0) }
    }

    /// Not on every key press: deleting the text would leave its last letter as the name.
    private func saveName() {
        guard let savedName, name != savedName else { return }
        engine.updateQueue(queueID, name: name)
        // An empty name keeps the old one.
        name = self.savedName ?? savedName
    }

    private var donePlacement: ToolbarItemPlacement {
        #if os(iOS)
        .confirmationAction
        #else
        .cancellationAction
        #endif
    }
}

struct QueueBudgetFooter: View {
    let cadence: BudgetCadence
    let hasBudget: Bool

    var body: some View {
        if hasBudget {
            Text(
                "\(QueueFormatting.cadencePillText(cadence)) · \(QueueFormatting.cadenceConversionHint(for: cadence))",
                bundle: .module
            )
            .monospacedDigit()
        } else {
            Text(
                """
                Items stay in order. This queue never counts as met and is suggested after budgeted queues \
                when you have free time.
                """,
                bundle: .module
            )
            .accessibilityIdentifier("queue-no-budget-footer")
        }
    }
}

struct QueueBudgetControls: View {
    let cadence: BudgetCadence
    let hasBudget: Bool
    let onChange: (BudgetCadence, Bool) -> Void

    init(cadence: BudgetCadence, hasBudget: Bool, onChange: @escaping (BudgetCadence, Bool) -> Void) {
        self.cadence = cadence
        self.hasBudget = hasBudget
        self.onChange = onChange
    }

    init(engine: PomodoroEngine, queue: BudgetedQueue) {
        self.init(cadence: queue.cadence, hasBudget: queue.hasBudget) { cadence, hasBudget in
            engine.updateQueue(queue.id, cadence: cadence, hasBudget: hasBudget)
        }
    }

    private enum Period {
        case weekly, daily, none
    }

    private var period: Binding<Period> {
        Binding(
            get: {
                guard hasBudget else { return .none }
                return cadence.isDaily ? .daily : .weekly
            },
            set: { period in
                if period == .none {
                    onChange(cadence, false)
                } else {
                    onChange(cadence.converted(toDaily: period == .daily), true)
                }
            }
        )
    }

    private var target: Binding<Int> {
        Binding(
            get: { cadence.targetMinutes },
            set: { minutes in
                onChange(cadence.isDaily ? .daily(targetMinutes: minutes) : .weekly(targetMinutes: minutes), true)
            }
        )
    }

    var body: some View {
        Picker(String(localized: "Budget period", bundle: .module), selection: period) {
            Text("Weekly", bundle: .module).tag(Period.weekly)
            Text("Daily", bundle: .module).tag(Period.daily)
            Text(String(localized: "queue.budget.period.none", defaultValue: "None", bundle: .module)).tag(Period.none)
        }
        .pickerStyle(.segmented)

        if hasBudget {
            let range = cadence.isDaily
                ? 10...BudgetCadence.maxDailyMinutes
                : 30...BudgetCadence.maxWeeklyMinutes
            Stepper(value: target, in: range, step: cadence.isDaily ? 5 : 15) {
                HStack {
                    Text(cadence.isDaily
                        ? String(localized: "Daily target", bundle: .module)
                        : String(localized: "Weekly target", bundle: .module))
                    Spacer()
                    Text(QueueFormatting.compactMinutes(cadence.targetMinutes))
                        .font(.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            }
            .accessibilityIdentifier("queue-budget-duration")
        }
    }
}
