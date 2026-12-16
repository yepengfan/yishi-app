import AppIntents
import SwiftUI
import WidgetKit
import YishiWidgets

struct YishiExtensionIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TaskWidgetIntentsPackage.self] }
}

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
