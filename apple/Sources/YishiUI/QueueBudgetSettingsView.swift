import SwiftUI
import YishiCore

struct QueueBudgetSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var engine: PomodoroEngine
    let queueID: UUID
    @State private var showingDeleteConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                if let queue = engine.queues.first(where: { $0.id == queueID }) {
                    Section {
                        QueueBudgetControls(engine: engine, queue: queue)
                    } footer: {
                        QueueBudgetFooter(cadence: queue.cadence)
                    }
                    if engine.activeSession?.queueID != queueID {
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
            .confirmationDialog(
                String(localized: "Delete this queue?", bundle: .module),
                isPresented: $showingDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Delete Queue", bundle: .module), role: .destructive) {
                    dismiss()
                    engine.deleteQueue(queueID)
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            }
        }
        .frame(minWidth: 360)
    }
}

struct QueueBudgetFooter: View {
    let cadence: BudgetCadence

    var body: some View {
        Text(
            "\(QueueFormatting.cadencePillText(cadence)) · \(QueueFormatting.cadenceConversionHint(for: cadence))",
            bundle: .module
        )
            .monospacedDigit()
    }
}

struct QueueBudgetControls: View {
    let engine: PomodoroEngine
    let queue: BudgetedQueue

    var body: some View {
        let isDailyBinding = Binding<Bool>(
            get: { queue.cadence.isDaily },
            set: { newIsDaily in
                let converted = queue.cadence.converted(toDaily: newIsDaily)
                engine.updateQueue(queue.id, cadence: converted)
            }
        )
        let targetBinding = Binding<Int>(
            get: { queue.cadence.targetMinutes },
            set: { newMinutes in
                let updated: BudgetCadence = queue.cadence.isDaily
                    ? .daily(targetMinutes: newMinutes)
                    : .weekly(targetMinutes: newMinutes)
                engine.updateQueue(queue.id, cadence: updated)
            }
        )
        let step = queue.cadence.isDaily ? 5 : 15
        let range = queue.cadence.isDaily
            ? 10...BudgetCadence.maxDailyMinutes
            : 30...BudgetCadence.maxWeeklyMinutes
        Group {
            Picker(String(localized: "Budget period", bundle: .module), selection: isDailyBinding) {
                Text("Weekly", bundle: .module).tag(false)
                Text("Daily", bundle: .module).tag(true)
            }
            .pickerStyle(.segmented)

            Stepper(value: targetBinding, in: range, step: step) {
                HStack {
                    Text(queue.cadence.isDaily
                        ? String(localized: "Daily target", bundle: .module)
                        : String(localized: "Weekly target", bundle: .module))
                    Spacer()
                    Text(QueueFormatting.compactMinutes(queue.cadence.targetMinutes))
                        .font(.body.weight(.semibold).monospacedDigit())
                }
            }
        }
    }
}
