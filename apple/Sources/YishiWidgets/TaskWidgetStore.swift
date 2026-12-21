import Foundation
import OSLog
#if os(macOS)
import Security
#endif
import WidgetKit
import YishiCore

public struct TaskWidgetStore: Sendable {
    private static let logger = Logger(subsystem: "com.yepengfan.yishi", category: "widgets")
    private let file: URL

    public init?(bundle: Bundle = .main) {
        guard let group = bundle.object(forInfoDictionaryKey: "YishiWidgetAppGroup") as? String else { return nil }
        #if os(macOS)
        // Unsandboxed QA builds intentionally omit the app's normal entitlements.
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil)
                  as? [String],
              groups.contains(group) else { return nil }
        #endif
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        file = container.appending(component: "task-widgets.json")
    }

    func load() -> TaskWidgetSnapshot? {
        do {
            return try JSONDecoder().decode(TaskWidgetSnapshot.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            Self.logger.error("Widget snapshot read failed: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }

    public func publish(_ snapshot: TaskWidgetSnapshot) {
        guard load() != snapshot else { return }
        do {
            try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
            WidgetCenter.shared.reloadTimelines(ofKind: NextUpWidget.kind)
            WidgetCenter.shared.reloadTimelines(ofKind: QuadrantsWidget.kind)
            WidgetCenter.shared.reloadTimelines(ofKind: TodayWidget.kind)
        } catch {
            Self.logger.error("Widget snapshot write failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
