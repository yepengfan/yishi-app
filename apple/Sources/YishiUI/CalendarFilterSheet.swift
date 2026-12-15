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
                .navigationTitle(String(localized: "Calendar", bundle: .module))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done", bundle: .module)) {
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

            Text("Connect Calendar", bundle: .module)
                .font(.title3.weight(.semibold))

            Text(
                "Connect Calendar to see free focus time and meeting conflicts from your Apple, Google, and other calendars.",
                bundle: .module
            )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            Button {
                Task {
                    await controller.requestAccess()
                }
            } label: {
                Text("Allow Calendar Access", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: 240)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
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

            Text("Calendar Access Is Off", bundle: .module)
                .font(.title3.weight(.semibold))

            Text("Grant full Calendar access in Settings to show your Apple, Google, and other calendars.", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            Button {
                Self.openSystemSettings()
            } label: {
                Text("Open Settings", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: 220)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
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
                String(localized: "No Calendars Available", bundle: .module),
                systemImage: "calendar",
                description: Text("Calendars appear here after you add an iCloud or Google account in Calendar.", bundle: .module)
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

    static func openSystemSettings() {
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
