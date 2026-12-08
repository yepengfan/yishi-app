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
                .activityBackgroundTint(.clear)
        } dynamicIsland: { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            let isStale = context.isStale

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FocusLiveProgressRing(snapshot: snapshot, isStale: isStale, size: 34)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FocusLiveTimerText(
                        snapshot: snapshot,
                        isStale: isStale,
                        font: .system(size: 26, weight: .light),
                        isCompact: false
                    )
                    .frame(maxWidth: 92, alignment: .trailing)
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FocusDynamicIslandExpandedHeaderView(snapshot: snapshot, isStale: isStale)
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
