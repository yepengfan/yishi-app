import SwiftUI
import YishiCore

struct SettingsRootView: View {
    let engine: PomodoroEngine

    var body: some View {
        NavigationStack {
            Form {
                NavigationLink {
                    FocusPreferencesView(engine: engine)
                } label: {
                    LabeledContent {
                        Text(summary)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    } label: {
                        Label {
                            Text("Focus", bundle: .module)
                        } icon: {
                            Image(systemName: "timer")
                        }
                    }
                }
                .navigationLinkIndicatorVisibility(.visible)
                .accessibilityIdentifier("focus-settings-link")
            }
            .formStyle(.grouped)
            .navigationTitle(YishiTab.settings.title)
        }
    }

    private var summary: String {
        let focus = FocusText.minutes(engine.settings.focusMinutes)
        let rest = FocusText.minutes(engine.settings.breakMinutes)
        return String(localized: "\(focus) · Break \(rest)", bundle: .module)
    }
}

private struct FocusPreferencesView: View {
    let engine: PomodoroEngine

    var body: some View {
        Form {
            lengthControl(
                String(localized: "Focus Length", bundle: .module),
                value: focusLength,
                range: FocusSettings.focusRange,
                id: "focus-length"
            )
            lengthControl(
                String(localized: "Break Length", bundle: .module),
                value: breakLength,
                range: FocusSettings.breakRange,
                id: "break-length"
            )
            #if os(macOS)
            LabeledContent {
                VStack(alignment: .leading) {
                    behaviorPicker
                        .labelsHidden()
                        .pickerStyle(.radioGroup)
                        .fixedSize()
                }
            } label: {
                Text("When Time Is Up", bundle: .module)
            }
            #else
            behaviorPicker
            #endif
            Section {
                Toggle(isOn: timerAlerts) {
                    Text("Time's Up Alerts", bundle: .module)
                }
                .toggleStyle(.switch)
                .accessibilityIdentifier("timer-alerts-toggle")
            } footer: {
                #if os(iOS)
                Text("Alerts when a focus block or break ends. Vibrates only when iPhone is in Silent Mode.", bundle: .module)
                #else
                Text("Shows a notification when a focus block or break ends.", bundle: .module)
                #endif
            }
            #if os(iOS)
            if let recorder = engine.mindfulBreakRecorder {
                MindfulBreakSettingsSection(engine: engine, recorder: recorder)
            }
            #endif
        }
        #if os(macOS)
        .formStyle(.grouped)
        #else
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle(Text("Focus", bundle: .module))
    }

    private var behaviorPicker: some View {
        Picker(selection: endBehavior) {
            Text("Start a break automatically", bundle: .module)
                .tag(FocusEndBehavior.automaticBreak)
            Text("Keep counting (flow overtime)", bundle: .module)
                .tag(FocusEndBehavior.keepCounting)
        } label: {
            Text("When Time Is Up", bundle: .module)
        }
        .accessibilityIdentifier("focus-end-behavior")
    }

    private func lengthControl(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, id: String) -> some View {
        #if os(macOS)
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: value, format: .number.grouping(.never))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 44)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("\(id)-field")
                Stepper(title, value: value, in: range)
                    .labelsHidden()
                    .accessibilityIdentifier(id)
                Text("minutes", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
        }
        #else
        Stepper(value: value, in: range) {
            LabeledContent(title, value: FocusText.minutes(value.wrappedValue))
                .monospacedDigit()
        }
        .accessibilityIdentifier(id)
        #endif
    }

    private var focusLength: Binding<Int> {
        Binding { engine.settings.focusMinutes } set: { newValue in
            engine.settings = FocusSettings(
                focusMinutes: newValue, breakMinutes: engine.settings.breakMinutes, endBehavior: engine.settings.endBehavior,
                timerAlertsEnabled: engine.settings.timerAlertsEnabled
            )
        }
    }

    private var breakLength: Binding<Int> {
        Binding { engine.settings.breakMinutes } set: { newValue in
            engine.settings = FocusSettings(
                focusMinutes: engine.settings.focusMinutes, breakMinutes: newValue, endBehavior: engine.settings.endBehavior,
                timerAlertsEnabled: engine.settings.timerAlertsEnabled
            )
        }
    }

    private var endBehavior: Binding<FocusEndBehavior> {
        Binding { engine.settings.endBehavior } set: { newValue in
            engine.settings = FocusSettings(
                focusMinutes: engine.settings.focusMinutes, breakMinutes: engine.settings.breakMinutes, endBehavior: newValue,
                timerAlertsEnabled: engine.settings.timerAlertsEnabled
            )
        }
    }

    private var timerAlerts: Binding<Bool> {
        Binding { engine.settings.timerAlertsEnabled } set: { engine.settings.timerAlertsEnabled = $0 }
    }
}
