import Foundation
import YishiCore

/// Each preference has its own cloud key so editing one field preserves changes to the other fields.
@MainActor
public final class FocusSettingsSync {
    private enum Field: String, CaseIterable {
        case focusMinutes, breakMinutes, endBehavior, bedtime, wakeTime
    }

    private let defaults: UserDefaults
    private let cloud: NSUbiquitousKeyValueStore?
    private let prefix: String
    private var settings = FocusSettings()
    private var changeObserver: (any NSObjectProtocol)?
    private weak var engine: PomodoroEngine?

    public convenience init(bundle: Bundle = .main) {
        let environment = bundle.object(forInfoDictionaryKey: "YishiCloudKitEnvironment") as? String
        let container = bundle.object(forInfoDictionaryKey: "YishiCloudKitContainer") as? String
        self.init(
            namespace: "\(bundle.bundleIdentifier ?? "Yishi").\(environment ?? "local")",
            defaults: .standard,
            cloud: environment != nil && container?.hasPrefix("iCloud.") == true ? .default : nil
        )
    }

    init(namespace: String, defaults: UserDefaults, cloud: NSUbiquitousKeyValueStore? = nil) {
        self.prefix = "\(namespace).focusSettings."
        self.defaults = defaults
        self.cloud = cloud
    }

    isolated deinit {
        if let changeObserver { NotificationCenter.default.removeObserver(changeObserver) }
    }

    public func attach(to engine: PomodoroEngine) {
        self.engine = engine
        if let cloud, changeObserver == nil {
            changeObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: nil
            ) { [weak self] _ in
                Task { @MainActor in self?.load() }
            }
            cloud.synchronize()
        }
        load()
        engine.observeSettingsChanges { [weak self] in self?.save($0) }
    }

    private func key(_ field: Field) -> String { prefix + field.rawValue }
    private var timerAlertsKey: String { prefix + "timerAlertsEnabled" }

    private func value(for field: Field) -> Any? {
        cloud?.object(forKey: key(field)) ?? defaults.object(forKey: key(field))
    }

    private func load() {
        let defaults = FocusSettings()
        settings = FocusSettings(
            focusMinutes: value(for: .focusMinutes) as? Int ?? defaults.focusMinutes,
            breakMinutes: value(for: .breakMinutes) as? Int ?? defaults.breakMinutes,
            endBehavior: (value(for: .endBehavior) as? String).flatMap(FocusEndBehavior.init(rawValue:)) ?? defaults.endBehavior,
            timerAlertsEnabled: self.defaults.object(forKey: timerAlertsKey) as? Bool ?? defaults.timerAlertsEnabled,
            sleep: SleepSchedule(
                bedtime: value(for: .bedtime) as? Int ?? defaults.sleep.bedtime,
                wakeTime: value(for: .wakeTime) as? Int ?? defaults.sleep.wakeTime
            )
        )
        engine?.settings = settings
        write(settings.focusMinutes, for: .focusMinutes, toCloud: false)
        write(settings.breakMinutes, for: .breakMinutes, toCloud: false)
        write(settings.endBehavior.rawValue, for: .endBehavior, toCloud: false)
        write(settings.sleep.bedtime, for: .bedtime, toCloud: false)
        write(settings.sleep.wakeTime, for: .wakeTime, toCloud: false)
    }

    private func save(_ newSettings: FocusSettings) {
        if newSettings.focusMinutes != settings.focusMinutes {
            write(newSettings.focusMinutes, for: .focusMinutes)
        }
        if newSettings.breakMinutes != settings.breakMinutes {
            write(newSettings.breakMinutes, for: .breakMinutes)
        }
        if newSettings.endBehavior != settings.endBehavior {
            write(newSettings.endBehavior.rawValue, for: .endBehavior)
        }
        if newSettings.sleep.bedtime != settings.sleep.bedtime {
            write(newSettings.sleep.bedtime, for: .bedtime)
        }
        if newSettings.sleep.wakeTime != settings.sleep.wakeTime {
            write(newSettings.sleep.wakeTime, for: .wakeTime)
        }
        if newSettings.timerAlertsEnabled != settings.timerAlertsEnabled {
            defaults.set(newSettings.timerAlertsEnabled, forKey: timerAlertsKey)
        }
        settings = newSettings
    }

    private func write(_ value: Any, for field: Field, toCloud: Bool = true) {
        let key = key(field)
        defaults.set(value, forKey: key)
        if toCloud { cloud?.set(value, forKey: key) }
    }
}
