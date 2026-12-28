import SwiftUI
import YishiCore
#if os(iOS)
import UIKit
#endif

extension View {
    /// Shows the content once the data file is open, and repeats a failed open or save.
    func storageGate(engine: PomodoroEngine, onOpenURL: @escaping (URL) -> Void = { _ in }) -> some View {
        modifier(StorageGate(engine: engine, openLink: onOpenURL))
    }
}

/// Without the gate, a file that is closed for a moment would look like an app without any tasks.
private struct StorageGate: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var waitingLink: URL?
    let engine: PomodoroEngine
    let openLink: (URL) -> Void

    private struct RetryKey: Equatable {
        let needsRetry: Bool
        let phase: ScenePhase
    }

    private var isReady: Bool { engine.storageStatus.isReady }

    func body(content: Content) -> some View {
        Group {
            if isReady {
                content
            } else {
                YishiPalette.canvasBackground.ignoresSafeArea().accessibilityHidden(true)
            }
        }
        .onOpenURL { link in
            if isReady { openLink(link) } else { waitingLink = link }
        }
        .onChange(of: isReady) { _, isReady in
            guard isReady, let link = waitingLink else { return }
            waitingLink = nil
            openLink(link)
        }
        // A deletion becomes final even when its undo pill is not on screen.
        .task(id: engine.pendingDeletion?.id) {
            guard let notice = engine.pendingDeletion else { return }
            try? await Task.sleep(for: .seconds(max(0, notice.expiresAt.timeIntervalSince(engine.currentDate))))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) { engine.finishUndo(id: notice.id) }
        }
        #if os(iOS)
        // The system can stop the app at any time from here, so the deletion is sent now.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { engine.finishDeletion() }
        }
        #endif
        .task(id: RetryKey(needsRetry: engine.storageStatus.needsRetry, phase: scenePhase)) {
            while !Task.isCancelled, engine.storageStatus.needsRetry {
                engine.retryStorage(isAppActive: isAppActive, isDeviceUnlocked: isDeviceUnlocked)
                try? await Task.sleep(for: isReady || !isAppActive ? .seconds(5) : .milliseconds(300))
            }
        }
    }

    #if os(iOS)
    private var isAppActive: Bool { scenePhase == .active }
    private var isDeviceUnlocked: Bool { UIApplication.shared.isProtectedDataAvailable }
    #else
    // A Mac runs apps only for a person who is logged in, and its files stay open while the screen is locked.
    private var isAppActive: Bool { true }
    private var isDeviceUnlocked: Bool { true }
    #endif
}
