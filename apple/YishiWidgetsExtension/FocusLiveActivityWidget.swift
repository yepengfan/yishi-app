import ActivityKit
import SwiftUI
import WidgetKit
import YishiCore
import YishiLiveActivity
import YishiUI

struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            phaseView(snapshot, isStale: context.isStale) { displayed in
                FocusLiveActivityLockScreenView(snapshot: displayed)
            }
            .widgetURL(FocusLiveActivitySnapshot.deepLinkURL)
            .activityBackgroundTint(.clear)
        } dynamicIsland: { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            let isStale = context.isStale

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    phaseView(snapshot, isStale: isStale) { displayed in
                        FocusLiveProgressRing(snapshot: displayed, size: 34)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    phaseView(snapshot, isStale: isStale) { displayed in
                        FocusLiveTimerText(
                            snapshot: displayed, font: .system(size: 26, weight: .light), isCompact: false
                        )
                    }
                    .frame(maxWidth: 92, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    phaseView(snapshot, isStale: isStale) { displayed in
                        FocusDynamicIslandExpandedHeaderView(snapshot: displayed)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                phaseView(snapshot, isStale: isStale) { displayed in
                    FocusDynamicIslandIconView(snapshot: displayed)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                phaseView(snapshot, isStale: isStale) { displayed in
                    FocusLiveTimerText(snapshot: displayed)
                }
                .frame(maxWidth: 52, alignment: .trailing)
                .padding(.trailing, 2)
            } minimal: {
                phaseView(snapshot, isStale: isStale) { displayed in
                    FocusDynamicIslandIconView(snapshot: displayed)
                }
            }
            .widgetURL(FocusLiveActivitySnapshot.deepLinkURL)
            .keylineTint(snapshot.isOverrunStyle(isStale: isStale) ? YishiPalette.overrun : YishiPalette.focus)
        }
    }

    @ViewBuilder
    private func phaseView<Content: View>(
        _ snapshot: FocusLiveActivitySnapshot,
        isStale: Bool,
        @ViewBuilder content: @escaping (FocusLiveActivitySnapshot) -> Content
    ) -> some View {
        if isStale, let breakEnd = snapshot.automaticBreakEndAt, breakEnd > .now {
            // The app can be suspended throughout both transitions.
            TimelineView(.explicit([.now, breakEnd])) { context in
                content(snapshot.rendered(isStale: true, at: context.date))
            }
        } else {
            content(snapshot.rendered(isStale: isStale, at: .now))
        }
    }
}
