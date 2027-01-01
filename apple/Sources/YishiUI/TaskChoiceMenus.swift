import SwiftUI
import YishiCore

/// The estimate of a task as its menu holds it.
struct EstimateChoice: Equatable {
    static let presets = [25, 60, 120]

    /// `nil` leaves the estimate to the app.
    var minutes: Int?
    /// Another length was chosen, so the minutes have a row of their own, whatever number is set there.
    private(set) var picksMinutes: Bool

    init(minutes: Int?) {
        self.minutes = minutes
        picksMinutes = minutes.map { !Self.presets.contains($0) } ?? false
    }

    enum Option: Hashable {
        case automatic, preset(Int), other
    }

    var option: Option {
        get { picksMinutes ? .other : minutes.map(Option.preset) ?? .automatic }
        set {
            switch newValue {
            case .automatic: self = EstimateChoice(minutes: nil)
            case .preset(let preset): self = EstimateChoice(minutes: preset)
            case .other: (minutes, picksMinutes) = (minutes ?? 60, true)
            }
        }
    }
}

/// The date menu of the small New Task sheet and the full form.
struct TaskDueMenu: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Binding var due: DueChoice
    let now: Date

    var body: some View {
        let day = Binding { due.day(now: now, calendar: calendar) } set: { due.choose($0, now: now, calendar: calendar) }
        TaskChoiceMenu(
            label: Text("Date", bundle: .module),
            value: PlanningFormatting.dueValue(of: due, now: now, calendar: calendar, locale: locale),
            isChanged: due.date != nil, id: "task-add-day"
        ) {
            ForEach(DueChoice.Day.allCases, id: \.self) {
                Text(PlanningFormatting.dueOption($0, of: due, now: now, calendar: calendar, locale: locale))
            }
        } selection: {
            day
        } more: {
            if due.date != nil {
                Toggle(isOn: $due.isAllDay) { Text("All day", bundle: .module) }
            }
        }
    }
}

/// The date that is not in the menu.
struct TaskDueRow: View {
    @Binding var due: DueChoice

    var body: some View {
        if let date = due.date {
            DatePicker(
                selection: Binding { date } set: { due.date = $0 },
                displayedComponents: due.isAllDay ? .date : [.date, .hourAndMinute]
            ) {
                if due.isAllDay { Text("Date", bundle: .module) } else { Text("Date and Time", bundle: .module) }
            }
            .monospacedDigit()
            .accessibilityIdentifier("task-add-date")
        }
    }
}

struct TaskImportanceMenu: View {
    /// Keeps the exact score of a task until the other word is chosen.
    @Binding var score: Double

    var body: some View {
        let isImportant = Binding { score >= TaskItem.importanceThreshold } set: { important in
            guard important != (score >= TaskItem.importanceThreshold) else { return }
            score = (important ? TaskImportancePreset.important : .normal).score
        }
        TaskChoiceMenu(
            label: Text("Importance", bundle: .module),
            value: PlanningFormatting.importanceLabel(isImportant: isImportant.wrappedValue),
            isChanged: !isImportant.wrappedValue, id: "task-add-importance"
        ) {
            ForEach([true, false], id: \.self) { Text(PlanningFormatting.importanceLabel(isImportant: $0)) }
        } selection: {
            isImportant
        }
    }
}

struct TaskEstimateMenu: View {
    @Environment(\.locale) private var locale
    @Binding var choice: EstimateChoice
    /// The full form shows the estimate of the app and has room for another length.
    var automaticMinutes: Int?

    var body: some View {
        TaskChoiceMenu(
            label: Text("Estimated duration", bundle: .module), value: value, isChanged: choice.minutes != nil,
            id: "task-add-estimate"
        ) {
            Text(automaticTitle).tag(EstimateChoice.Option.automatic)
            ForEach(EstimateChoice.presets, id: \.self) {
                Text(FocusText.compactMinutes($0, locale: locale)).tag(EstimateChoice.Option.preset($0))
            }
            if automaticMinutes != nil {
                Text("Other Duration…", bundle: .module).tag(EstimateChoice.Option.other)
            }
        } selection: {
            $choice.option
        }
    }

    private var value: String {
        choice.minutes.map { FocusText.compactMinutes($0, locale: locale) }
            ?? automaticMinutes.map { PlanningFormatting.durationLabel(minutes: $0) }
            ?? String(localized: "Auto estimate", bundle: .module)
    }

    private var automaticTitle: String {
        automaticMinutes.map {
            String(localized: "Automatic, about \(FocusText.compactMinutes($0, locale: locale))", bundle: .module)
        } ?? String(localized: "Automatic", bundle: .module)
    }
}

/// A native menu that shows its value on a capsule.
private struct TaskChoiceMenu<Value: Hashable, Options: View, More: View>: View {
    let label: Text
    let value: String
    let isChanged: Bool
    let id: String
    @ViewBuilder let options: Options
    let selection: () -> Binding<Value>
    @ViewBuilder var more: More

    var body: some View {
        Menu {
            Picker(selection: selection()) { options } label: { label }
                .pickerStyle(.inline)
                .labelsHidden()
            more
        } label: {
            HStack(spacing: 4) {
                Text(value).multilineTextAlignment(.leading)
                #if os(iOS)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                #endif
            }
        }
        .menuOrder(.fixed)
        .taskChoiceChip(isChanged: isChanged)
        // Very large text wraps inside the button.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
    }
}

extension TaskChoiceMenu where More == EmptyView {
    init(
        label: Text, value: String, isChanged: Bool, id: String,
        @ViewBuilder options: () -> Options, selection: @escaping () -> Binding<Value>
    ) {
        self.init(
            label: label, value: value, isChanged: isChanged, id: id, options: options, selection: selection
        ) { EmptyView() }
    }
}

extension View {
    /// A native bordered capsule. A choice that differs from the default is tinted.
    func taskChoiceChip(isChanged: Bool) -> some View {
        menuStyle(.button)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(isChanged ? YishiPalette.focus : Color.primary)
            .tint(isChanged ? YishiPalette.focus : nil)
    }
}
