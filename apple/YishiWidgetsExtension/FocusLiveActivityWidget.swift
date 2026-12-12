import ActivityKit
import SwiftUI
import WidgetKit
import YishiCore
import YishiLiveActivity

struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            phaseView(snapshot, isStale: context.isStale) { displayed in
                let colors = displayed.tint.backgroundColors
                FocusLiveActivityCard(snapshot: displayed, placement: .lockScreen)
                    .background(LinearGradient(
                        colors: colors,
                        startPoint: UnitPoint(x: 0.35, y: 0),
                        endPoint: UnitPoint(x: 0.65, y: 1)
                    ))
                    .activityBackgroundTint(colors.last)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(snapshot.deepLinkURL)
        } dynamicIsland: { context in
            let snapshot = context.attributes.makeSnapshot(state: context.state)
            let isStale = context.isStale

            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    phaseView(snapshot, isStale: isStale) { displayed in
                        FocusLiveActivityCard(snapshot: displayed, placement: .expandedIsland)
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            } compactLeading: {
                phaseView(snapshot, isStale: isStale, content: compactRing)
                    .padding(.leading, 2)
            } compactTrailing: {
                phaseView(snapshot, isStale: isStale) { displayed in
                    FocusLiveTimerText(timer: displayed.timer, color: displayed.tint.islandColor, alignment: .trailing)
                        .frame(maxWidth: 50, alignment: .trailing)
                }
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.trailing, 2)
            } minimal: {
                phaseView(snapshot, isStale: isStale, content: compactRing)
            }
            .widgetURL(snapshot.deepLinkURL)
            .keylineTint(snapshot.rendered(isStale: isStale, at: .now).tint.islandColor)
        }
    }

    private func compactRing(_ snapshot: FocusLiveActivitySnapshot) -> some View {
        FocusLiveProgressRing(ring: snapshot.ring, color: snapshot.tint.islandColor, size: 18)
            .accessibilityLabel(snapshot.mode.accessibilityTitle)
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
