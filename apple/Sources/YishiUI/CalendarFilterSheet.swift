import SwiftUI
import YishiCore

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Lightweight native sheet for requesting Apple Calendar (`EventKit`) permission and
/// toggling individual synced calendars (iCloud, Google, etc.) on/off.
public struct CalendarFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var engine: PomodoroEngine
    @Bindable private var controller: CalendarTimelineController

    public init(
        engine: PomodoroEngine,
        controller: CalendarTimelineController
    ) {
        self.engine = engine
        self.controller = controller
    }

    public var body: some View {
        NavigationStack {
            content
                .navigationTitle("日历")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            dismiss()
                        }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 380, idealWidth: 420, minHeight: 360, idealHeight: 440)
        #else
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch controller.authorizationState {
        case .notDetermined:
            permissionPromptView
        case .denied, .restricted, .writeOnly:
            settingsGuidanceView
        case .fullAccess:
            calendarListView
        }
    }

    private var permissionPromptView: some View {
        VStack(spacing: 18) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(YishiPalette.focus)

            Text("连接系统日历")
                .font(.title3.weight(.semibold))

            Text("连接系统日历，自动读取 Apple 日历及在系统「日历」中登录的 Google 等日历，在时间轴上预览空闲专注时段与会议冲突。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            Button {
                Task {
                    await controller.requestAccess()
                }
            } label: {
                Text("允许读取系统日历")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: 240)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(YishiPalette.focus)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settingsGuidanceView: some View {
        VStack(spacing: 18) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)

            Text("尚未开启日历读取权限")
                .font(.title3.weight(.semibold))

            Text("请在系统设置中为「Next - 一事」开启完全日历访问权限，以便同步 Apple 与 Google 等系统日历。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            Button {
                openSystemSettings()
            } label: {
                Text("前往系统设置")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: 220)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(YishiPalette.focus)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var calendarListView: some View {
        let groups = controller.groupedCalendars
        if groups.isEmpty {
            ContentUnavailableView(
                "暂无可用日历",
                systemImage: "calendar",
                description: Text("在系统「日历」中添加 iCloud 或 Google 账号后，此处会自动显示。")
            )
        } else {
            List {
                ForEach(groups, id: \.accountName) { group in
                    Section(group.accountName) {
                        ForEach(group.calendars) { calendar in
                            Toggle(isOn: visibilityBinding(for: calendar.id)) {
                                HStack(spacing: 10) {
                                    Image(systemName: symbolName(for: calendar.sourceKind))
                                        .font(.subheadline)
                                        .foregroundStyle(accentColor(for: calendar.sourceKind))
                                        .frame(width: 20)
                                    Text(calendar.title)
                                        .font(.body)
                                }
                            }
                            .tint(YishiPalette.focus)
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
        }
    }

    private func visibilityBinding(for calendarID: String) -> Binding<Bool> {
        Binding(
            get: { !engine.isCalendarHidden(calendarID) },
            set: { isVisible in
                engine.setCalendarHidden(calendarID, hidden: !isVisible)
            }
        )
    }

    private func symbolName(for kind: CalendarSourceKind) -> String {
        switch kind {
        case .google:
            return "globe"
        case .apple:
            return "icloud"
        case .other:
            return "calendar"
        }
    }

    private func accentColor(for kind: CalendarSourceKind) -> Color {
        switch kind {
        case .google:
            return YishiPalette.overrun
        case .apple:
            return YishiPalette.quadrantQ2Accent
        case .other:
            return .secondary
        }
    }

    private func openSystemSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #elseif os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}
