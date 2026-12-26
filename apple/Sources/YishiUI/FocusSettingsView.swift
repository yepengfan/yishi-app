import SwiftUI
import YishiCore

struct SettingsRootView: View {
    let engine: PomodoroEngine

    var body: some View {
        NavigationStack {
            Form {
                FocusRoundSection(engine: engine)
                AlertSettingsSection(engine: engine)
                SleepSettingsSection(engine: engine)
            }
            .formStyle(.grouped)
            .navigationTitle(YishiTab.settings.title)
        }
    }
}

/// A row title with a terracotta symbol.
struct SettingsLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(YishiPalette.focus)
        }
    }
}

private struct FocusRoundSection: View {
    let engine: PomodoroEngine

    var body: some View {
        Section {
            FocusRoundRow(settings: engine.settings)
            lengthControl(
                SettingsLabel(title: String(localized: "Focus", bundle: .module), systemImage: "timer"),
                value: focusLength,
                range: FocusSettings.focusRange,
                id: "focus-length"
            )
            lengthControl(
                SettingsLabel(title: String(localized: "Break", bundle: .module), systemImage: "cup.and.saucer"),
                value: breakLength,
                range: FocusSettings.breakRange,
                id: "break-length"
            )
            LabeledContent {
                #if os(macOS)
                VStack(alignment: .leading) {
                    behaviorPicker
                        .pickerStyle(.radioGroup)
                        .accessibilityIdentifier("focus-end-behavior")
                        .fixedSize()
                }
                #else
                behaviorMenu
                #endif
            } label: {
                spokenByControl(behaviorLabel)
            }
        }
    }

    private var behaviorLabel: SettingsLabel {
        SettingsLabel(title: String(localized: "When Time Is Up", bundle: .module), systemImage: "flag")
    }

    private var behaviorPicker: some View {
        Picker(selection: endBehavior) {
            ForEach(FocusEndBehavior.allCases, id: \.self) { Text(name(of: $0)) }
        } label: {
            behaviorLabel
        }
        .labelsHidden()
    }

    #if os(iOS)
    /// A menu picker pads and truncates its value, so "Keep Counting" would not fit beside the title on a 390 point iPhone.
    private var behaviorMenu: some View {
        Menu {
            behaviorPicker.pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text(name(of: engine.settings.endBehavior))
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .multilineTextAlignment(.leading)
            // The plain secondary style would be a lighter accent inside a menu label.
            .foregroundStyle(Color.secondary)
        }
        .accessibilityLabel(behaviorLabel.title)
        .accessibilityValue(name(of: engine.settings.endBehavior))
        .accessibilityIdentifier("focus-end-behavior")
    }
    #endif

    private func name(of behavior: FocusEndBehavior) -> String {
        switch behavior {
        case .automaticBreak: String(localized: "Start Break", bundle: .module)
        case .keepCounting: String(localized: "Keep Counting", bundle: .module)
        }
    }

    private func lengthControl(_ label: SettingsLabel, value: Binding<Int>, range: ClosedRange<Int>, id: String) -> some View {
        #if os(macOS)
        LabeledContent {
            HStack(spacing: 6) {
                TextField(label.title, value: value, format: .number.grouping(.never))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 44)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("\(id)-field")
                Stepper(label.title, value: value, in: range)
                    .labelsHidden()
                    .accessibilityIdentifier(id)
                Text("minutes", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
        } label: {
            label
        }
        #else
        LabeledContent {
            HStack(spacing: 10) {
                // The stepper speaks the length.
                Text("\(value.wrappedValue) min", bundle: .module)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityHidden(true)
                Stepper(label.title, value: value, in: range)
                    .labelsHidden()
                    .accessibilityValue(FocusText.minutes(value.wrappedValue))
                    .accessibilityIdentifier(id)
            }
        } label: {
            spokenByControl(label)
        }
        #endif
    }

    /// On iPhone and iPad, VoiceOver would read the title of these rows once alone and once more with the control.
    private func spokenByControl(_ label: SettingsLabel) -> some View {
        #if os(iOS)
        label.accessibilityHidden(true)
        #else
        label
        #endif
    }

    private var focusLength: Binding<Int> {
        Binding { engine.settings.focusMinutes } set: { engine.settings.focusMinutes = $0 }
    }

    private var breakLength: Binding<Int> {
        Binding { engine.settings.breakMinutes } set: { engine.settings.breakMinutes = $0 }
    }

    private var endBehavior: Binding<FocusEndBehavior> {
        Binding { engine.settings.endBehavior } set: { engine.settings.endBehavior = $0 }
    }
}

private struct AlertSettingsSection: View {
    let engine: PomodoroEngine

    var body: some View {
        #if os(iOS)
        if let recorder = engine.mindfulBreakRecorder {
            Section {
                alertsToggle
                MindfulBreakSettingsRows(engine: engine, recorder: recorder)
            } footer: {
                MindfulBreakDeniedText(recorder: recorder)
            }
        } else {
            Section { alertsToggle }
        }
        #else
        Section { alertsToggle }
        #endif
    }

    private var alertsToggle: some View {
        Toggle(isOn: timerAlerts) {
            SettingsLabel(title: String(localized: "Time's Up Alerts", bundle: .module), systemImage: "bell")
        }
        .toggleStyle(.switch)
        .accessibilityIdentifier("timer-alerts-toggle")
    }

    private var timerAlerts: Binding<Bool> {
        Binding { engine.settings.timerAlertsEnabled } set: { engine.settings.timerAlertsEnabled = $0 }
    }
}
