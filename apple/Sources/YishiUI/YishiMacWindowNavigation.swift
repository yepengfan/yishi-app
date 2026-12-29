#if os(macOS)
import Observation
import SwiftUI

@MainActor
@Observable
public final class YishiMacWindowNavigation {
    public static let windowID = "next-main"

    var requestedTasks = false
    var requestedSettings = false
    var requestedPage: YishiTab?
    /// The requested page is Tasks, and it opens the New Task sheet.
    var requestedPageAddsTask = false
    var requestedNewTask = false

    public func showSettings() { requestedSettings = true }

    /// A sheet or an alert has to be answered first, so nothing typed there is lost.
    private var isWaitingForAnswer: Bool {
        NSApp.windows.contains { $0.identifier?.rawValue == Self.windowID && $0.attachedSheet != nil }
    }

    func show(_ page: YishiTab) {
        guard !isWaitingForAnswer else { return }
        requestedPageAddsTask = false
        requestedPage = page
    }

    func addTask() {
        guard !isWaitingForAnswer else { return }
        requestedPageAddsTask = true
        requestedPage = .tasks
    }

    public init() {}
}

/// File > New Task, and the pages in the View menu.
public struct YishiNavigationCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    private let navigation: YishiMacWindowNavigation

    public init(navigation: YishiMacWindowNavigation) {
        self.navigation = navigation
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button {
                navigation.addTask()
                openWindow(id: YishiMacWindowNavigation.windowID)
            } label: {
                Text("New Task", bundle: .module)
            }
            .keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(before: .sidebar) {
            pageButton(.schedule, key: "1")
            pageButton(.tasks, key: "2")
            pageButton(.queue, key: "3")
            Divider()
        }
    }

    private func pageButton(_ page: YishiTab, key: KeyEquivalent) -> some View {
        Button(page.title) {
            navigation.show(page)
            openWindow(id: YishiMacWindowNavigation.windowID)
        }
        .keyboardShortcut(key, modifiers: .command)
    }
}

private struct NewTaskCommandReceiver: ViewModifier {
    @Environment(YishiMacWindowNavigation.self) private var navigation: YishiMacWindowNavigation?
    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: navigation?.requestedNewTask, initial: true) { _, requested in
            guard requested == true else { return }
            navigation?.requestedNewTask = false
            action()
        }
    }
}

extension View {
    func onNewTaskCommand(perform action: @escaping () -> Void) -> some View {
        modifier(NewTaskCommandReceiver(action: action))
    }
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
