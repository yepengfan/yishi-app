// Compile with swiftc -parse-as-library. Pass a seeded debug app and screenshot directory.
import AppKit
import ApplicationServices
import Foundation

private struct SmokeFailure: Error, CustomStringConvertible {
    let description: String
}

@main
@MainActor
private struct MenuBarSmokeTest {
    private static let first = "11111111-1111-1111-1111-111111111111"
    private static let recurring = "22222222-2222-2222-2222-222222222222"
    private static let reading = "33333333-3333-3333-3333-333333333333"
    private static let useFixtureCommand = ProcessInfo.processInfo.environment["YISHI_MENU_BAR_DIRECT_OPEN"] == "1"

    static func main() async {
        do {
            try await run()
        } catch {
            FileHandle.standardError.write(Data("FAIL: \(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func run() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else { throw SmokeFailure(description: "Expected a seeded .app and screenshot directory") }
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess(), CGPreflightScreenCaptureAccess() else {
            throw SmokeFailure(description: "Accessibility, input and screen recording permissions are required")
        }
        let appURL = URL(filePath: arguments[1], directoryHint: .isDirectory)
        guard Bundle(url: appURL)?.object(forInfoDictionaryKey: "YishiSeedDemo") as? String == "MENU" else {
            throw SmokeFailure(description: "This smoke test only launches the dedicated MENU seed build")
        }
        let output = URL(filePath: arguments[2], directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let mouse = CGEvent(source: nil)?.location
        defer { if let mouse { CGWarpMouseCursorPosition(mouse) } }

        let focused = ProcessInfo.processInfo.environment["YISHI_MENU_BAR_FOCUSED"] == "1"
        for language in focused ? ["en"] : ["en", "zh-Hans"] {
            for dark in focused ? [false] : [false, true] {
                for state in SceneState.allCases {
                    let configuration = NSWorkspace.OpenConfiguration()
                    configuration.createsNewApplicationInstance = true
                    configuration.arguments = [
                        "--seed-demo", "--demo-menu-state=\(state.rawValue)", dark ? "--demo-dark" : "--demo-light",
                        "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
                    ] + (useFixtureCommand ? ["--demo-menu-direct-open"] : [])
                    let running = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
                    defer { if !running.isTerminated { running.forceTerminate() } }
                    let app = AXUIElementCreateApplication(running.processIdentifier)
                    let name = "\(language)-\(dark ? "dark" : "light")-\(state.rawValue)"
                    try await openPanel(app, reason: name)
                    try await checkState(state, app: app, chinese: language != "en")
                    if !useFixtureCommand {
                        let status = try await wait("status item while the panel is open") { statusItem(app) }
                        try capture(frame(of: status), to: output.appending(path: "\(name)-status.png"))
                    }
                    try await screenshot(app: running, dark: dark, output: output.appending(path: "\(name).png"))
                    if language == "en" && !dark { try await exerciseV3(state, app: app) }
                    print("Passed \(name)")
                    running.terminate()
                    _ = try await wait("seeded app exits") { running.isTerminated ? true : nil }
                }
            }
        }
        if !focused { try await exerciseLegacyActions(appURL: appURL, output: output) }
    }

    private enum SceneState: String, CaseIterable {
        case idle, focusing, rest = "break", breakOver = "break-over", overrun, empty

        var readout: String? {
            switch self {
            case .idle, .empty: nil
            case .focusing: "19:00"
            case .rest: "04:12"
            case .breakOver: "00:00"
            case .overrun: "03:20"
            }
        }
    }

    private static func checkState(_ state: SceneState, app: AXUIElement, chinese: Bool) async throws {
        let panel = try await wait("menu panel for \(state.rawValue)") { panelWindow(app) }
        try require(timerText(in: panel) == state.readout, "Unexpected card readout for \(state.rawValue)")
        if let readout = state.readout {
            if !useFixtureCommand {
                let visible = try await wait("status item matches \(readout)") {
                    statusItem(app).map(title).flatMap { $0 == readout ? $0 : nil }
                }
                try require(visible == readout, "Unexpected status readout")
            }
            _ = try element("menu-current-title", in: panel)
        } else if state == .empty {
            let expected = chinese ? "今天没有到期的任务" : "No tasks due today"
            try require(title(element("menu-no-tasks", in: panel)) == expected, "Missing localized empty state")
        } else {
            _ = try element("menu-next-title", in: panel)
        }
        if state != .empty {
            let heading = chinese ? "今天 · 7" : "Today · 7"
            try require(title(element("menu-today-heading", in: panel)) == heading, "Unexpected Today heading")
            try require(find("menu-task-row-\(first)", in: panel) == nil, "The card task repeats in the list")
        }
    }

    private static func exerciseV3(_ state: SceneState, app: AXUIElement) async throws {
        let panel = try await wait("panel for interaction") { panelWindow(app) }
        switch state {
        case .idle:
            try movePointer(to: element("menu-today-heading", in: panel))
            try require(find("menu-task-start-\(recurring)", in: panel) == nil, "Row play is visible before focus")
            try await startRow(recurring, in: panel, app: app)
            let timer = try await wait("row moved to timer card") {
                panelWindow(app).flatMap { candidate in
                    timerText(in: candidate) == "25:00" && find("menu-task-row-\(recurring)", in: candidate) == nil
                        ? candidate : nil
                }
            }
            try press(element("menu-current-complete", in: timer))
            _ = try await expectIdle(app)
            print("Passed row start and title-circle completion")
        case .focusing:
            try press(element("menu-timer-stop", in: panel))
            let next = try await expectIdle(app)
            try verifyEffort("20 partial minutes", in: next)
            print("Passed early Stop")
            try press(element("menu-next-start", in: next))
            try await exerciseSteps(app)
        case .overrun:
            let task = title(try element("menu-current-title", in: panel))
            try press(element("menu-timer-stop", in: panel))
            let next = try await expectIdle(app)
            if title(try element("menu-next-title", in: next)) == task {
                try verifyEffort("3 completed blocks", in: next)
            } else {
                try await startRow(first, in: next, app: app)
                let restarted = try await wait("the stopped task restarts in the card") {
                    panelWindow(app).flatMap { candidate in
                        find("menu-current-title", in: candidate).map(title) == task ? candidate : nil
                    }
                }
                try verifyEffort("3 completed blocks", in: restarted)
            }
            print("Passed Stop after planned time")
        case .rest:
            try press(element("Skip Break", in: panel))
            let breakOver = try await wait("Skip Break shows the finished break") {
                panelWindow(app).flatMap { timerText(in: $0) == "00:00" ? $0 : nil }
            }
            try require(find("Skip Break", in: breakOver) == nil, "Skip Break remains visible after the break")
            try press(element("Start Next Focus", in: breakOver))
            _ = try await wait("Start Next Focus resumes terracotta focus") {
                panelWindow(app).flatMap { timerText(in: $0) == "25:00" ? $0 : nil }
            }
            print("Passed Skip Break and Start Next Focus")
        case .breakOver, .empty:
            break
        }
    }

    private static func startRow(_ taskID: String, in panel: AXUIElement, app: AXUIElement) async throws {
        let completion = try element("menu-task-complete-\(taskID)", in: panel)
        let result = AXUIElementSetAttributeValue(completion, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        try require(result == .success, "Could not focus the task row: \(result.rawValue)")
        let start = try await wait("row play on keyboard focus") {
            panelWindow(app).flatMap { find("menu-task-start-\(taskID)", in: $0) }
        }
        try press(start)
    }

    private static func exerciseSteps(_ app: AXUIElement) async throws {
        let id = "focus-current-step"
        let draft = try await wait("draft step") { panelWindow(app).flatMap { find(id, in: $0) } }
        try require(title(draft).contains("Write the first draft"), "Expected the draft step first")
        try press(draft)
        let undo = try await wait("step Undo", timeout: .seconds(2)) {
            panelWindow(app).flatMap { find("task-step-undo", in: $0) }
        }
        try press(undo)
        let restored = try await wait("Undo restores the draft step") {
            panelWindow(app).flatMap { find(id, in: $0) }.flatMap { title($0).contains("Write the first draft") ? $0 : nil }
        }
        try press(restored)
        let last = try await wait("last step") {
            panelWindow(app).flatMap { find(id, in: $0) }.flatMap { title($0).contains("Ask a colleague") ? $0 : nil }
        }
        try press(last)
        let confirm = try await wait("native all-steps-done confirmation") {
            windows(app).compactMap { window in find("All steps done", in: window).flatMap { _ in
                find("Complete Task", in: window)
            } }.first
        }
        try press(confirm)
        // The native alert can finish dismissing the panel after AXPress returns.
        let next: AXUIElement
        do {
            next = try await expectIdle(app)
        } catch is SmokeFailure {
            guard panelWindow(app) == nil else { throw SmokeFailure(description: "Last step did not complete the task") }
            try await openPanel(app, reason: "after confirming the last step")
            next = try await expectIdle(app)
        }
        try require(find("menu-task-row-\(first)", in: next) == nil, "Completed task remains in Today")
        try require(find("menu-next-title", in: next).map(title) != "Quarterly review report", "Completed task remains Next")
        print("Passed step Undo and last-step confirmation")
    }

    private static func expectIdle(_ app: AXUIElement) async throws -> AXUIElement {
        try await wait("panel returns to Next") {
            panelWindow(app).flatMap { find("menu-next-title", in: $0) != nil && timerText(in: $0) == nil ? $0 : nil }
        }
    }

    private static func verifyEffort(_ expected: String, in panel: AXUIElement) throws {
        let summary = try element("task-effort-summary", in: panel)
        let effort = attribute(summary, kAXValueAttribute) as? String ?? title(summary)
        try require(effort.contains(expected), "Expected \(expected) in effort summary: \(effort)")
    }

    private static func exerciseLegacyActions(appURL: URL, output: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = ["--seed-demo", "--demo-menu=many", "--demo-dark", "-AppleLanguages", "(en)"]
            + (useFixtureCommand ? ["--demo-menu-direct-open"] : [])
        let running = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        defer { if !running.isTerminated { running.forceTerminate() } }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        try await openPanel(app, reason: "legacy focus and scrolling interactions")
        try await exerciseActions(app, running: running, screenshots: output)
        running.terminate()
        _ = try await wait("seeded app exits") { running.isTerminated ? true : nil }
    }

    private static func exerciseActions(_ app: AXUIElement, running: NSRunningApplication, screenshots: URL) async throws {
        let panel = try await wait("panel for completion") { panelWindow(app) }
        let completeID = "menu-task-complete-\(recurring)"
        let startID = "menu-task-start-\(recurring)"
        try await checkScrolling(panel, firstRow: completeID)
        try movePointer(to: element("menu-today-heading", in: panel))
        try require(find(startID, in: panel) == nil, "Start Timer should be hidden before hover or focus")
        try movePointer(to: element(completeID, in: panel))
        _ = try await wait("hover reveals Start Timer") { panelWindow(app).flatMap { find(startID, in: $0) } }
        try await screenshot(app: running, dark: true, output: screenshots.appending(path: "en-dark-idle-hover.png"))
        try movePointer(to: element("menu-today-heading", in: panel))
        _ = try await wait("Start Timer hides after hover ends") {
            guard let panel = panelWindow(app), find(startID, in: panel) == nil else { return nil as Bool? }
            return true
        }

        let complete = try element(completeID, in: panel)
        let focused = AXUIElementSetAttributeValue(complete, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        try require(focused == .success, "Completion button does not accept keyboard focus: \(focused.rawValue)")
        try await waitForFocus(completeID, in: app)
        _ = try await wait("focus reveals Start Timer") { panelWindow(app).flatMap { find(startID, in: $0) } }
        key(48)
        try await waitForFocus(startID, in: app)
        key(123)
        try await waitForFocus(completeID, in: app)
        print("Hover and keyboard focus reveal Start Timer; Tab and left arrow move between task buttons")

        try require(!title(complete).isEmpty, "Missing completion accessibility label")
        try press(complete)
        _ = try await wait("completion checkmark row") {
            guard let panel = panelWindow(app), let row = find(completeID, in: panel),
                  attribute(row, kAXEnabledAttribute) as? Bool == false else { return nil as AXUIElement? }
            return row
        }
        _ = try await wait("completed row removed while panel stays open") {
            guard let panel = panelWindow(app), find(completeID, in: panel) == nil else { return nil as AXUIElement? }
            return panel
        }
        if let main = mainWindow(app) {
            try press(try checkedElement(attribute(main, kAXCloseButtonAttribute), "main close button"))
            _ = try await wait("close main window") { mainWindow(app) == nil ? true : nil }
        }
        if panelWindow(app) == nil { try await openPanel(app, reason: "after closing Tasks") }
        let startPanel = try await wait("panel for Start Timer") { panelWindow(app) }
        let nextTitle = title(try element("menu-next-title", in: startPanel))
        try press(try element("menu-next-start", in: startPanel))
        let runningPanel = try await wait("next card starts timer") {
            guard let panel = panelWindow(app), let current = find("menu-current-title", in: panel),
                  title(current) == nextTitle else { return nil as AXUIElement? }
            return panel
        }
        try require(mainWindow(app) == nil, "Start Timer opened the main window")
        try press(try element("menu-timer-toggle", in: runningPanel))
        let paused = try await wait("paused timer card") {
            guard let panel = panelWindow(app), find("Paused", in: panel) != nil else { return nil as AXUIElement? }
            return panel
        }
        try await screenshot(app: running, dark: true, output: screenshots.appending(path: "en-dark-paused-many.png"))
        try press(try element("menu-timer-toggle", in: paused))

        try movePointer(to: element("menu-task-complete-\(reading)", in: runningPanel))
        let start = try await wait("start the other task") {
            panelWindow(app).flatMap { find("menu-task-start-\(reading)", in: $0) }
        }
        try press(start)
        let confirm = try await wait("switch-timer confirmation") {
            windows(app).compactMap { find("End Session and Switch", in: $0) }.first
        }
        try click(confirm)
        let switched = try await wait("timer starts for the confirmed task") {
            guard let panel = panelWindow(app), find("menu-task-complete-\(reading)", in: panel) == nil,
                  find("menu-current-title", in: panel).map(title) != nextTitle else {
                return nil as AXUIElement?
            }
            return panel
        }
        try press(try element("Open Next", in: switched))
        let reopened = try await wait("Open Next reopens Tasks") { mainWindow(app) }
        try require(title(reopened) == "Tasks", "Open Next opened a destination other than Tasks")
        _ = try await wait("Open Next dismisses the panel") { panelWindow(app) == nil ? true : nil }
        try await openPanel(app, reason: "after Open Next")
        key(31, flags: .maskCommand)
        _ = try await wait("Command-O dismisses the panel") { panelWindow(app) == nil ? true : nil }
        let existing = try await wait("Open Next focuses the existing Tasks window") { mainWindow(app) }
        try require(CFEqual(reopened, existing), "Open Next created a second main window")
        try await openPanel(app, reason: "after Command-O")
        try click(existing)
        _ = try await wait("outside click dismisses the panel") { panelWindow(app) == nil ? true : nil }
        print("Completed a repeating task, started a timer with the main window closed, and opened one Tasks window")
        print("Confirmed a timer switch, opened the existing Tasks window with Command-O, and dismissed by clicking outside")
    }

    private static func checkScrolling(_ panel: AXUIElement, firstRow: String) async throws {
        let anchor = try element(firstRow, in: panel)
        let initialY = try center(of: anchor).y
        try movePointer(to: anchor)
        wheel(-200)
        _ = try await wait("the due list scrolls without moving the panel") {
            guard let currentY = try? center(of: anchor).y, currentY < initialY - 5 else { return nil as Bool? }
            return true
        }
        wheel(200)
        _ = try await wait("the due list returns to its start") {
            guard let currentY = try? center(of: anchor).y, abs(currentY - initialY) <= 1 else { return nil as Bool? }
            return true
        }
        print("The compact due list scrolls independently of the card and footer")
    }

    private static func wheel(_ pixels: Int32) {
        CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: pixels, wheel2: 0, wheel3: 0
        )?.post(tap: .cghidEventTap)
    }

    private static func waitForFocus(_ identifier: String, in app: AXUIElement) async throws {
        _ = try await wait("keyboard focus on \(identifier)") {
            guard let panel = panelWindow(app), let button = find(identifier, in: panel),
                  attribute(button, kAXFocusedAttribute) as? Bool == true else { return nil as AXUIElement? }
            return button
        }
    }

    private static func key(_ code: CGKeyCode, flags: CGEventFlags = []) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func openPanel(_ app: AXUIElement, reason: String) async throws {
        if useFixtureCommand {
            if panelWindow(app) != nil { return }
            let command = try await wait("the debug native panel command") {
                guard let bar = try? checkedElement(attribute(app, kAXMenuBarAttribute), "application menu bar"),
                      let proof = children(bar).first(where: { title($0) == "Menu Bar Proof" }) else { return nil as AXUIElement? }
                return find("Open Native Panel", in: proof)
            }
            try press(command)
            let screen = CGDisplayBounds(CGMainDisplayID())
            _ = try await wait("the debug command opens the native panel on screen") {
                panelWindow(app).flatMap { panel in
                    (try? frame(of: panel)).flatMap { screen.contains($0) ? panel : nil }
                }
            }
            print("Opened the native panel through its debug command (\(reason))")
            return
        }
        let bounds = CGDisplayBounds(CGMainDisplayID())
        var lastStatus = "status item unavailable"
        for attempt in 0..<3 {
            if panelWindow(app) != nil { return }
            for y in [40.0, 3.0, 0.0] {
                let point = CGPoint(x: bounds.maxX - 180, y: bounds.minY + y)
                CGWarpMouseCursorPosition(point)
                event(.mouseMoved, at: point)
                try await Task.sleep(for: .milliseconds(180))
            }
            guard let status = try? await wait("the revealed status item", for: { statusItem(app) }) else { continue }
            lastStatus = "status \(title(status)) at \(String(describing: try? frame(of: status)))"
            if attempt == 1 {
                AXUIElementPerformAction(status, kAXPressAction as CFString)
            } else if (try? click(status)) == nil {
                continue
            }
            do {
                _ = try await wait("panel opens", timeout: .seconds(2)) { panelWindow(app) }
                var statusPID: pid_t = 0
                AXUIElementGetPid(status, &statusPID)
                let host = NSRunningApplication(processIdentifier: statusPID)?.bundleIdentifier ?? "status item host"
                print("Opened the native panel through \(host) (\(reason))")
                return
            } catch is SmokeFailure {
                continue
            }
        }
        var extras: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute as CFString, &extras)
        throw SmokeFailure(description: "Could not open the Next panel \(reason): \(lastStatus); AXExtrasMenuBar \(result.rawValue)")
    }

    private static func click(_ element: AXUIElement) throws {
        let point = try center(of: element)
        CGWarpMouseCursorPosition(point)
        event(.leftMouseDown, at: point)
        event(.leftMouseUp, at: point)
    }

    private static func event(_ type: CGEventType, at point: CGPoint) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }

    private static func movePointer(to element: AXUIElement) throws {
        let point = try center(of: element)
        CGWarpMouseCursorPosition(point)
        event(.mouseMoved, at: point)
    }

    private static func screenshot(app: NSRunningApplication, dark: Bool, output: URL) async throws {
        let application = AXUIElementCreateApplication(app.processIdentifier)
        let window = try await wait("native panel window") { panelWindow(application) }
        let panel = try frame(of: window)
        let screen = CGDisplayBounds(CGMainDisplayID())
        try require(screen.contains(panel), "Native panel \(panel) is outside the main screen \(screen)")
        let crop = panel.insetBy(dx: -18, dy: -6).intersection(screen).integral
        let backdropFrame = CGRect(x: crop.minX, y: screen.maxY - crop.maxY, width: crop.width, height: crop.height)
        let backdrop = NSWindow(contentRect: backdropFrame, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.level = .floating
        backdrop.backgroundColor = NSColor(white: dark ? 0.11 : 0.96, alpha: 1)
        backdrop.ignoresMouseEvents = true
        backdrop.orderFrontRegardless()
        defer { backdrop.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(140))
        try capture(crop, to: output)
    }

    private static func capture(_ crop: CGRect, to output: URL) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/screencapture")
        let rectangle = [crop.minX, crop.minY, crop.width, crop.height].map { String(Int($0)) }.joined(separator: ",")
        process.arguments = ["-x", "-R", rectangle, output.path]
        try process.run()
        process.waitUntilExit()
        try require(process.terminationStatus == 0 && FileManager.default.fileExists(atPath: output.path), "Screenshot failed")
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private static func checkedElement(_ value: CFTypeRef?, _ name: String) throws -> AXUIElement {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { throw SmokeFailure(description: "Missing \(name)") }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func statusItem(_ app: AXUIElement) -> AXUIElement? {
        if let bar = try? checkedElement(attribute(app, kAXExtrasMenuBarAttribute), "status bar"),
           let item = children(bar).first {
            return item
        }

        var pid: pid_t = 0
        AXUIElementGetPid(app, &pid)
        return menuBarAgentItems().first { item in
            attribute(item, kAXRoleAttribute) as? String == kAXButtonRole && ownedBy(item, pid: pid)
        }
    }

    private static func menuBarAgentItems() -> [AXUIElement] {
        guard let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first
        else { return [] }
        return windows(AXUIElementCreateApplication(agent.processIdentifier)).flatMap(descendants)
    }

    private static func ownedBy(_ element: AXUIElement, pid: pid_t) -> Bool {
        var owner: pid_t = 0
        return AXUIElementGetPid(element, &owner) == .success && owner == pid
    }

    private static func panelWindow(_ app: AXUIElement) -> AXUIElement? {
        windows(app).first { window in
            find("menu-open-next", in: window) != nil || find("menu-today-heading", in: window) != nil ||
                find("menu-no-tasks", in: window) != nil
        }
    }

    private static func mainWindow(_ app: AXUIElement) -> AXUIElement? {
        windows(app).first { identifier($0) == "next-main" }
    }

    private static func windows(_ app: AXUIElement) -> [AXUIElement] {
        attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func descendants(_ element: AXUIElement) -> [AXUIElement] {
        children(element).flatMap { [$0] + descendants($0) }
    }

    private static func title(_ element: AXUIElement) -> String {
        (attribute(element, kAXTitleAttribute) as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? attribute(element, kAXValueAttribute) as? String
            ?? attribute(element, kAXDescriptionAttribute) as? String ?? ""
    }

    private static func identifier(_ element: AXUIElement) -> String {
        attribute(element, kAXIdentifierAttribute) as? String ?? ""
    }

    private static func timerText(in window: AXUIElement) -> String? {
        find("menu-timer-readout", in: window).map(title)
    }

    private static func find(_ name: String, in window: AXUIElement) -> AXUIElement? {
        descendants(window).first { identifier($0) == name || title($0) == name }
    }

    private static func element(_ name: String, in window: AXUIElement) throws -> AXUIElement {
        guard let found = find(name, in: window) else { throw SmokeFailure(description: "Missing \(name)") }
        return found
    }

    private static func press(_ element: AXUIElement) throws {
        let name = title(element)
        let id = identifier(element)
        let role = attribute(element, kAXRoleAttribute) as? String ?? "element"
        let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
        try require(result == .success, "Could not press \(role) \(name) \(id): \(result.rawValue)")
    }

    private static func center(of element: AXUIElement) throws -> CGPoint {
        let frame = try frame(of: element)
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private static func frame(of element: AXUIElement) throws -> CGRect {
        guard let position = attribute(element, kAXPositionAttribute), let size = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else {
            throw SmokeFailure(description: "Missing bounds for \(title(element))")
        }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin)
        AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &dimensions)
        try require(dimensions.width > 0 && dimensions.height > 0, "Invalid bounds for \(title(element))")
        return CGRect(origin: origin, size: dimensions).integral
    }

    private static func wait<Value>(
        _ description: String, timeout: Duration = .seconds(5), for value: () -> Value?
    ) async throws -> Value {
        let deadline = ContinuousClock.now + timeout
        repeat {
            if let result = value() { return result }
            try await Task.sleep(for: .milliseconds(100))
        } while ContinuousClock.now < deadline
        throw SmokeFailure(description: "Timed out waiting for \(description)")
    }

    private static func require(_ condition: Bool, _ description: String) throws {
        if !condition { throw SmokeFailure(description: description) }
    }
}
