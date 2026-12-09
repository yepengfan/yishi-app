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
                Section("队列名称与标识") {
                    TextField("例如：读书、论文精读、英语精听", text: $name)

                    HStack(spacing: 14) {
                        Text("色标")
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
                    Picker("预算周期", selection: $isDaily) {
                        Text("按周").tag(false)
                        Text("按天").tag(true)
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
                            Text(isDaily ? "每日目标" : "每周目标")
                            Spacer()
                            Text(QueueFormatting.compactMinutes(targetMinutes))
                                .font(.body.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                    }
                } header: {
                    Text("时间预算")
                } footer: {
                    Text(
                        "\(QueueFormatting.cadencePillText(cadence)) · \(QueueFormatting.cadenceConversionHint(for: cadence))"
                    )
                    .monospacedDigit()
                }

                Section("首项内容（选填）") {
                    TextField("输入第一本想读的书或第一篇论文", text: $firstItemTitle)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("新建队列")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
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
