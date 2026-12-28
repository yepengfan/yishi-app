import Foundation
import os
import YishiCore
import YishiSync
#if os(iOS)
import UIKit
#endif

/// App-side support for the data file.
@MainActor
enum YishiStorageSupport {
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "Storage")

    /// Logs every state of the data file, and opens a closed one as soon as the device is unlocked.
    static func watch(_ engine: PomodoroEngine, sync: CloudFocusSync?) {
        var isReady = engine.storageStatus.isReady
        engine.observeStorageStatus { status in
            log(status)
            if status.isReady, !isReady { Task { await sync?.refresh() } }
            isReady = status.isReady
        }
        #if os(iOS)
        NotificationCenter.default.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { _ = engine.openStorage() }
        }
        #endif
    }

    /// Codes and counts only, never a title or a path.
    private static func log(_ status: FocusStorageStatus) {
        if case .waiting(let failure) = status.access {
            logger.error("The data file cannot be opened now: \(describe(failure), privacy: .public)")
        }
        if let failure = status.saveFailure {
            logger.error("Changes are not saved: \(describe(failure), privacy: .public)")
        }
        if let recovery = status.recovery {
            logger.notice("""
            The data file was not read in full on \(recovery.date, privacy: .public): \
            \(recovery.damagedPlaces) damaged places, \(recovery.unreadCount) records set aside, \
            closed: \(recovery.couldNotOpen), copy kept: \(recovery.copyName != nil)
            """)
        }
        if status == FocusStorageStatus() { logger.info("The data file is open and saved") }
    }

    private static func describe(_ failure: FocusStorageFailure) -> String {
        "\(failure.domain) \(failure.code), system \(failure.systemCode.map(String.init) ?? "none")"
    }

    /// What sync reports. Nil in a build without iCloud, which then has no row in Settings.
    @MainActor static func monitor(of sync: CloudFocusSync?) -> SyncMonitor? {
        #if DEBUG
        if let demoMonitor { return demoMonitor }
        #endif
        return sync?.monitor
    }

    #if DEBUG
    @MainActor private static let demoMonitor = argument("--demo-sync=").map { SyncMonitor.demo($0) }

    static func demoStore(_ snapshot: FocusStoreSnapshot) -> (any FocusStoreProtocol)? {
        argument("--demo-storage=").flatMap(DebugStorageStore.Demo.init).map { DebugStorageStore($0, snapshot: snapshot) }
    }

    private static func argument(_ prefix: String) -> String? {
        ProcessInfo.processInfo.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }
    #endif

    #if DEBUG && os(iOS) && targetEnvironment(simulator)
    /// Puts a made-up data file in place before the real launch path opens it.
    static func installTestStore() {
        guard let content = ProcessInfo.processInfo.environment["YISHI_TEST_STORE"] else { return }
        let url = CloudFocusSync.localStore().fileURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(content.utf8).write(to: url)
    }
    #endif
}
