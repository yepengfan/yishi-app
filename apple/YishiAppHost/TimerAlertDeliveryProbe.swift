#if DEBUG
#if os(macOS)
import AppKit
#endif
import Foundation
import SwiftUI
import UserNotifications
import YishiCore

struct TimerAlertDeliveryProbe: View {
    static let probeArgument = "--demo-timer-delivery-probe"
    static let seedArgument = "--demo-timer-delivery-seed"
    private static let seedBody = "Timer delivery migration fixture"

    @State private var delivered = "Loading"
    @State private var background = "None"
    #if os(iOS)
    @State private var timeSensitive = "Loading"
    #endif

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains(Self.probeArgument) {
            VStack(alignment: .trailing) {
                Text(verbatim: "Delivered timer alerts").fontWeight(.semibold)
                Text(verbatim: delivered).accessibilityIdentifier("timer-delivered-alerts")
                #if os(iOS)
                Text(verbatim: timeSensitive).accessibilityIdentifier("timer-time-sensitive-setting")
                #else
                if !ProcessInfo.processInfo.arguments.contains("--demo-timer-delivery-screenshots") {
                    Text(verbatim: background).accessibilityIdentifier("timer-background-alerts")
                }
                #endif
            }
            .font(.caption2)
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .padding(8)
            .allowsHitTesting(false)
            .task { await readDeliveryList() }
        }
    }

    private func readDeliveryList() async {
        let center = UNUserNotificationCenter.current()
        let seed = ProcessInfo.processInfo.arguments.contains(Self.seedArgument)
        let seedDelegate = LegacyTimerAlertDelegate()
        if seed {
            center.delegate = seedDelegate
            await seedLegacyAlerts(in: center)
        }
        defer { withExtendedLifetime(seedDelegate) {} }

        while !Task.isCancelled {
            #if os(iOS)
            // The system answers notSupported when the installed app lacks the Time Sensitive entitlement.
            let setting = switch await center.notificationSettings().timeSensitiveSetting {
            case .enabled: "Time Sensitive on"
            case .disabled: "Time Sensitive off"
            default: "Time Sensitive not supported"
            }
            if timeSensitive != setting { timeSensitive = setting }
            #endif
            let notifications = await center.deliveredNotifications()
            let timers = notifications.filter { TimerAlertRequest.Kind(rawValue: $0.request.content.categoryIdentifier) != nil }
            let latest: String
            if seed {
                let seeded = timers.filter { $0.request.content.body == Self.seedBody }.count
                latest = "\(seeded) seeded timer alerts"
            } else {
                latest = timers.isEmpty ? "None" : timers.map(\.request.content.title).sorted().joined(separator: " | ")
            }
            if delivered != latest { delivered = latest }
            #if os(macOS)
            if !NSApplication.shared.isActive, background != latest { background = latest }
            #endif
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func seedLegacyAlerts(in center: UNUserNotificationCenter) async {
        do {
            #if os(macOS)
            guard await center.notificationSettings().authorizationStatus == .authorized else { return }
            #else
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
            #endif
            for index in 0..<70 {
                let content = UNMutableNotificationContent()
                content.title = "Earlier timer alert"
                content.body = Self.seedBody
                let kind: TimerAlertRequest.Kind = index.isMultiple(of: 2) ? .focusEnd : .breakEnd
                content.categoryIdentifier = kind.rawValue
                let sessionID = UUID()
                let identifier = "\(kind.rawValue).\(sessionID.uuidString)"
                if kind == .breakEnd {
                    // A previous accelerated timer may have fired before the wall-clock date encoded in its payload.
                    content.userInfo = ["taskID": sessionID.uuidString, "fireDate": Date().timeIntervalSinceReferenceDate + 120]
                }
                let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
                try await center.add(request)
            }
        } catch {
            delivered = error.localizedDescription
        }
    }
}

private final class LegacyTimerAlertDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.list] }
}
#endif
