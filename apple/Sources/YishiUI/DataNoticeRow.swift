import SwiftUI
import YishiCore

/// The row above the tasks while something is really wrong with the data or with sync.
struct DataNoticeRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(SyncMonitor.self) private var sync: SyncMonitor?
    let engine: PomodoroEngine

    var body: some View {
        if let notice = DataNotice(storage: engine.storageStatus, sync: sync) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: notice.systemImage)
                        .foregroundStyle(YishiPalette.focus)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.title)
                            .font(.subheadline.weight(.semibold))
                        Text(notice.explanation)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("data-notice")

                button(for: notice)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(YishiPalette.focus)
                    .accessibilityIdentifier("data-notice-action")
            }
            .padding(12)
            .background(YishiPalette.cardSurface, in: .rect(cornerRadius: 15, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(YishiPalette.hairline, lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private func button(for notice: DataNotice) -> some View {
        switch notice {
        case .notSaved:
            Button(String(localized: "Try Again", bundle: .module)) {
                withAnimation { engine.retryStorage(isAppActive: true, isDeviceUnlocked: true) }
            }
        case .notFullyRead:
            Button(String(localized: "OK", bundle: .module)) { withAnimation { engine.acknowledgeRecovery() } }
        case .syncStopped:
            Button(String(localized: "OK", bundle: .module)) { withAnimation { sync?.acknowledgeProblem() } }
        }
    }
}

extension DataNotice {
    var title: String {
        switch self {
        case .notSaved: String(localized: "Your last changes weren't saved", bundle: .module)
        case .notFullyRead: String(localized: "Some data couldn't be read", bundle: .module)
        case .syncStopped: String(localized: "iCloud sync stopped", bundle: .module)
        }
    }

    var explanation: String {
        switch self {
        case .notSaved(isDiskFull: true):
            String(localized: "Your storage may be full. Try again before you close the app.", bundle: .module)
        case .notSaved(isDiskFull: false):
            String(localized: "Try again before you close the app.", bundle: .module)
        case .notFullyRead(.fromICloud):
            String(
                localized: """
                The original file is kept and wasn't overwritten. \
                Anything saved in iCloud is restored automatically.
                """,
                bundle: .module
            )
        case .notFullyRead(.onlyInCopy):
            String(localized: "The original file is kept and wasn't overwritten.", bundle: .module)
        case .notFullyRead(.afterUpdate):
            String(
                localized: "The original file is kept and wasn't overwritten. The app will try to read it again after an update.",
                bundle: .module
            )
        case .syncStopped(let problem): problem.explanation
        }
    }

    var systemImage: String {
        if case .syncStopped = self { "icloud.slash" } else { "exclamationmark.triangle" }
    }
}

private extension SyncProblem {
    var explanation: String {
        switch self {
        case .otherAccount:
            String(
                localized: """
                This device uses another iCloud account. Your tasks are on this device. \
                Sync resumes when you return to the earlier account.
                """,
                bundle: .module
            )
        case .storageFull:
            String(
                localized: "Your iCloud storage is full. Your tasks are on this device. Sync resumes when there is room.",
                bundle: .module
            )
        case .keepsFailing:
            String(
                localized: """
                Some changes keep failing to sync. Your tasks are on this device. \
                Update the app or open it again later.
                """,
                bundle: .module
            )
        }
    }
}

/// One line in Settings that says how sync is doing.
struct SyncSettingsSection: View {
    @Environment(SyncMonitor.self) private var sync: SyncMonitor?

    var body: some View {
        if let sync {
            Section {
                LabeledContent {
                    Text(sync.state.title)
                        .foregroundStyle(sync.state == .stopped ? AnyShapeStyle(YishiPalette.focus) : AnyShapeStyle(.secondary))
                } label: {
                    SettingsLabel(title: String(localized: "iCloud Sync", bundle: .module), systemImage: "icloud")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync-state")
            }
        }
    }
}

extension SyncState {
    var title: String {
        switch self {
        case .upToDate: String(localized: "Up to Date", bundle: .module)
        case .syncing: String(localized: "Syncing", bundle: .module)
        case .waitingForNetwork: String(localized: "Waiting for Network", bundle: .module)
        case .restoring: String(localized: "Restoring Data", bundle: .module)
        case .signedOut: String(localized: "Not Signed In to iCloud", bundle: .module)
        case .stopped: String(localized: "Stopped", bundle: .module)
        }
    }
}
