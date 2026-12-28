import SwiftUI
import YishiCore

/// Asked before a running or paused timer makes room for another item.
struct TimerSwitchQuestion: Equatable {
    let target: TimerTarget
    private let itemTitle: String
    private let recordedMinutes: Int

    @MainActor init?(engine: PomodoroEngine, target: TimerTarget) {
        guard let title = engine.title(for: target) else { return nil }
        self.target = target
        itemTitle = title
        recordedMinutes = Int(engine.elapsedFocusSeconds() / 60)
    }

    func title(locale: Locale? = nil) -> String {
        text(LocalizedStringResource("Switch to “\(itemTitle)”?", bundle: .atURL(Bundle.module.bundleURL)), locale)
    }

    func message(locale: Locale? = nil) -> String {
        let resource = recordedMinutes < 1
            ? LocalizedStringResource(
                "This session is under a minute. It will be recorded too.", bundle: .atURL(Bundle.module.bundleURL)
            )
            : LocalizedStringResource(
                "The \(recordedMinutes) minutes of this session will be recorded.", bundle: .atURL(Bundle.module.bundleURL)
            )
        return text(resource, locale)
    }

    private func text(_ resource: LocalizedStringResource, _ locale: Locale?) -> String {
        var resource = resource
        if let locale { resource.locale = locale }
        return String(localized: resource)
    }
}

extension View {
    func timerSwitchAlert(
        _ question: TimerSwitchQuestion?, isPresented: Binding<Bool>, onConfirm: @escaping (TimerTarget) -> Void
    ) -> some View {
        alert(Text(verbatim: question?.title() ?? ""), isPresented: isPresented, presenting: question) { question in
            Button(String(localized: "End and Start", bundle: .module)) { onConfirm(question.target) }
                #if os(macOS)
                // An iPhone draws the default button with black text on the app's tint, which is hard to read.
                .keyboardShortcut(.defaultAction)
                #endif
                .accessibilityIdentifier("timer-switch-confirm")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
                .accessibilityIdentifier("timer-switch-cancel")
        } message: { question in
            Text(verbatim: question.message())
        }
    }
}
