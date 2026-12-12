#if os(iOS)
import SwiftUI
import YishiCore

struct MindfulBreakSettingsSection: View {
    let engine: PomodoroEngine
    let recorder: MindfulBreakRecorder
    #if DEBUG && targetEnvironment(simulator)
    @State private var sampleReport: String?
    #endif

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { recorder.isEnabled }, set: { enabled in
                Task { await engine.setMindfulBreaksEnabled(enabled) }
            })) {
                Label {
                    Text("Record breaks as Mindful Minutes", bundle: .module)
                } icon: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(YishiPalette.healthHeart)
                }
            }
            .accessibilityIdentifier("mindful-break-toggle")
            .disabled(recorder.requestingAuthorization || recorder.authorization == .denied)
            .tint(YishiPalette.healthSwitchOn)
        } header: {
            Text("Apple Health", bundle: .module)
        } footer: {
            if recorder.authorization == .denied {
                Text(
                    "Health access is off. To allow Mindful Minutes, go to Settings › Health › Data Access & Devices › \(appName).",
                    bundle: .module
                )
                    .accessibilityIdentifier("mindful-break-denied")
            } else {
                Text(
                    """
                    Each finished break is saved to Health as one mindful session using its actual start and end times. \
                    Ending early saves the time you took. Breaks under 1 minute are skipped. iPhone only.
                    """,
                    bundle: .module
                )
            }
        }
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

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Next"
    }
}
#endif
