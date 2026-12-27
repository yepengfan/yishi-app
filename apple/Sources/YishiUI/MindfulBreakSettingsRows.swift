#if os(iOS)
import SwiftUI
import YishiCore

/// The Apple Health switch in the alerts section.
struct MindfulBreakSettingsRows: View {
    let engine: PomodoroEngine
    let recorder: MindfulBreakRecorder
    #if DEBUG && targetEnvironment(simulator)
    @State private var sampleReport: String?
    #endif

    var body: some View {
        Toggle(isOn: Binding(get: { recorder.isEnabled }, set: { enabled in
            Task { await engine.setMindfulBreaksEnabled(enabled) }
        })) {
            Label {
                Text("Breaks as Mindful Minutes", bundle: .module)
            } icon: {
                Image(systemName: "heart.fill")
                    .foregroundStyle(YishiPalette.healthHeart)
            }
        }
        .accessibilityIdentifier("mindful-break-toggle")
        .disabled(recorder.requestingAuthorization || recorder.authorization == .denied)
        .tint(YishiPalette.healthSwitchOn)
        .onAppear { recorder.refreshAuthorization() }
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--demo-health-probe"),
           recorder.authorization == .authorized {
            Text(verbatim: sampleReport ?? "Loading")
                .lineLimit(1)
                .accessibilityIdentifier("mindful-break-samples")
                .task {
                    await engine.refreshMindfulBreaks()
                    do {
                        let samples = try await AppleHealthMindfulBreakWriter.simulatorSamples()
                        sampleReport = samples.isEmpty ? "No samples" : samples
                    } catch {
                        sampleReport = "HealthKit error: \(error)"
                    }
                }
        }
        #endif
    }
}

/// Where to allow Health access. The section has no footer unless access is denied.
struct MindfulBreakDeniedText: View {
    let recorder: MindfulBreakRecorder

    var body: some View {
        if recorder.authorization == .denied {
            Text(
                "Health access is off. To allow Mindful Minutes, go to Settings › Health › Data Access & Devices › \(appName).",
                bundle: .module
            )
            .accessibilityIdentifier("mindful-break-denied")
        }
    }

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Next"
    }
}
#endif
