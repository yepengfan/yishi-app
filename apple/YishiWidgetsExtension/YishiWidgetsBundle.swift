import SwiftUI
import WidgetKit
import YishiWidgets

@main
struct YishiWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextUpWidget()
        QuadrantsWidget()
        #if os(iOS)
        FocusLiveActivityWidget()
        #endif
    }
}
