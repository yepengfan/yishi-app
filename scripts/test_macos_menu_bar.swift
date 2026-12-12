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

        for (language, dark, many, timing) in [
            ("en", false, true, true), ("en", false, false, false),
            ("en", true, true, false), ("en", true, false, true),
            ("zh-Hans", false, true, false), ("zh-Hans", false, false, true),
            ("zh-Hans", true, true, true), ("zh-Hans", true, false, false)
        ] {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.arguments = [
                "--seed-demo", dark ? "--demo-dark" : "--demo-light", many ? "--demo-menu=many" : "--demo-menu=none",
                "-AppleLanguages", "(\(language))", "-AppleLocale", language == "en" ? "en_AU" : "zh_CN"
            ] + (timing ? ["--demo-menu-start"] : [])
            let running = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            defer { running.terminate() }
            let app = AXUIElementCreateApplication(running.processIdentifier)
            try await openPanel(app, reason: "launch")
            let name = [
                language, dark ? "dark" : "light", timing ? "timing" : "idle", many ? "many" : "none"
            ].joined(separator: "-")
            try await checkPanel(app, name: name, many: many, timing: timing, chinese: language != "en")
            try await screenshot(app: running, output: output.appending(path: "\(name).png"))
            if language == "en" && dark && many && !timing {
                try await exerciseActions(app)
            }
            print("Passed \(name)")
            running.terminate()
            _ = try await wait("seeded app exits") { running.isTerminated ? true : nil }
        }
    }

    private static func checkPanel(_ app: AXUIElement, name: String, many: Bool, timing: Bool, chinese: Bool) async throws {
        let panel = try await wait("Due Today heading for \(name)") { panelWindow(app) }
        let elements = descendants(panel)
        try require(elements.contains { title($0) == (chinese ? "今日到期" : "Due Today") }, "Missing localized Due Today")
        if many {
            let rows = elements.filter { identifier($0).hasPrefix("menu-task-complete-") }
            try require(rows.count == 8 && identifier(rows[0]) == "menu-task-complete-\(first)", "Expected eight due rows")
            try require(elements.contains { title($0) == (chinese ? "另有 1 项…" : "1 more…") }, "Missing localized overflow")
        } else {
            let expected = chinese ? "今天没有到期任务" : "Nothing due today"
            try require(elements.contains { title($0) == expected }, "Missing localized empty state")
        }

        let current = timerText(in: panel)
        try require(timing == (current != nil), "Unexpected timer visibility")
        if let current {
            let updated = try await wait("matching live countdown") {
                guard let panel = panelWindow(app), let text = timerText(in: panel), text != current,
                      let status = statusItem(app), title(status) == text else { return nil as String? }
                return text
            }
            print("Countdown advanced \(current) to \(updated) and matched the status item")
        }
    }

    private static func exerciseActions(_ app: AXUIElement) async throws {
        let panel = try await wait("panel for completion") { panelWindow(app) }
        let firstComplete = "menu-task-complete-\(first)"
        let firstStart = "menu-task-start-\(first)"
        let focused = AXUIElementSetAttributeValue(
            try element(firstComplete, in: panel), kAXFocusedAttribute as CFString, kCFBooleanTrue
        )
        try require(focused == .success, "Completion button does not accept keyboard focus: \(focused.rawValue)")
        try await waitForFocus(firstComplete, in: app)
        key(48)
        try await waitForFocus(firstStart, in: app)
        key(123)
        try await waitForFocus(firstComplete, in: app)
        print("Tab moved to Start Timer and the left arrow returned to Mark Complete")

        let completeID = "menu-task-complete-\(recurring)"
        let complete = try element(completeID, in: panel)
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
        // Close the main window so a timer action has to work with the panel alone.
        if let main = mainWindow(app) {
            try press(try checkedElement(attribute(main, kAXCloseButtonAttribute), "main close button"))
            _ = try await wait("close main window") { mainWindow(app) == nil ? true : nil }
        }
        if panelWindow(app) == nil { try await openPanel(app, reason: "after closing Tasks") }
        let startPanel = try await wait("panel for Start Timer") { panelWindow(app) }
        let start = try element("menu-task-start-\(reading)", in: startPanel)
        try require(!title(start).isEmpty, "Missing start accessibility label")
        try press(start)
        let runningPanel = try await wait("direct timer start") {
            guard let panel = panelWindow(app), find("menu-task-timer-\(reading)", in: panel) != nil else { return nil as AXUIElement? }
            return panel
        }
        try require(mainWindow(app) == nil, "Start Timer opened the main window")
        try press(try element(firstStart, in: runningPanel))
        let confirm = try await wait("switch-timer confirmation") {
            windows(app).compactMap { find("End Session and Switch", in: $0) }.first
        }
        try click(confirm)
        let switched = try await wait("timer starts for the confirmed task") {
            guard let panel = panelWindow(app), find("menu-task-timer-\(first)", in: panel) != nil else {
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
        let bounds = CGDisplayBounds(CGMainDisplayID())
        for attempt in 0..<3 {
            if panelWindow(app) != nil { return }
            for y in [40.0, 3.0, 0.0] {
                let point = CGPoint(x: bounds.maxX - 180, y: bounds.minY + y)
                CGWarpMouseCursorPosition(point)
                event(.mouseMoved, at: point)
                try await Task.sleep(for: .milliseconds(180))
            }
            guard let status = statusItem(app) else { continue }
            if attempt == 1 {
                AXUIElementPerformAction(status, kAXPressAction as CFString)
            } else if (try? click(status)) == nil {
                continue
            }
            do {
                _ = try await wait("panel opens", timeout: .seconds(2)) { panelWindow(app) }
                return
            } catch is SmokeFailure {
                continue
            }
        }
        throw SmokeFailure(description: "Could not open the Next panel \(reason)")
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

    private static func screenshot(app: NSRunningApplication, output: URL) async throws {
        let windowNumber = try await wait("onscreen panel window number") {
            let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
            return windows.first {
                $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier &&
                    ($0[kCGWindowLayer as String] as? Int ?? 0) > 0
            }?[kCGWindowNumber as String] as? Int
        }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(windowNumber), output.path]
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
        guard let bar = try? checkedElement(attribute(app, kAXExtrasMenuBarAttribute), "status bar") else { return nil }
        return children(bar).first
    }

    private static func panelWindow(_ app: AXUIElement) -> AXUIElement? {
        windows(app).first { window in
            descendants(window).contains { title($0) == "Due Today" || title($0) == "今日到期" }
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
        guard let position = attribute(element, kAXPositionAttribute), let size = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else {
            throw SmokeFailure(description: "Missing bounds for \(title(element))")
        }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin)
        AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &dimensions)
        try require(dimensions.width > 0 && dimensions.height > 0, "Invalid bounds for \(title(element))")
        return CGPoint(x: origin.x + dimensions.width / 2, y: origin.y + dimensions.height / 2)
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
