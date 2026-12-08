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
            FocusLiveActivityLockScreenView(snapshot: snapshot, isStale: context.isStale)
                .widgetURL(FocusLiveActivitySnapshot.deepLinkURL)
                .activityBackgroundTint(nil)
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            let isStale = context.isStale

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FocusDynamicIslandExpandedHeaderView(snapshot: snapshot, isStale: isStale)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FocusLiveTimerText(
                        snapshot: snapshot,
                        isStale: isStale,
                        font: .title3.weight(.semibold),
                        isCompact: false
                    )
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FocusLiveProgressBar(snapshot: snapshot, isStale: isStale)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                }
            } compactLeading: {
                FocusDynamicIslandIconView(snapshot: snapshot, isStale: isStale)
                    .padding(.leading, 2)
            } compactTrailing: {
                FocusLiveTimerText(
                    snapshot: snapshot,
                    isStale: isStale,
                    font: .caption.weight(.semibold),
                    isCompact: true
                )
                .frame(maxWidth: 52, alignment: .trailing)
                .padding(.trailing, 2)
            } minimal: {
                FocusDynamicIslandIconView(snapshot: snapshot, isStale: isStale)
            }
            .widgetURL(FocusLiveActivitySnapshot.deepLinkURL)
            .keylineTint(snapshot.isOverrunStyle(isStale: isStale) ? YishiPalette.overrun : YishiPalette.focus)
        }
    }
}
