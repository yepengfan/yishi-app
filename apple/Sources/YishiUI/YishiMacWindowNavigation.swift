#if os(macOS)
import Observation
import SwiftUI

@MainActor
@Observable
public final class YishiMacWindowNavigation {
    public static let windowID = "next-main"

    var requestedTasks = false
    var requestedSettings = false

    public func showSettings() { requestedSettings = true }

    public init() {}
}

public struct YishiSettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    private let navigation: YishiMacWindowNavigation

    public init(navigation: YishiMacWindowNavigation) {
        self.navigation = navigation
    }

    public var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button {
                navigation.showSettings()
                openWindow(id: YishiMacWindowNavigation.windowID)
            } label: {
                Text("Settings…", bundle: .module)
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}
#endif
