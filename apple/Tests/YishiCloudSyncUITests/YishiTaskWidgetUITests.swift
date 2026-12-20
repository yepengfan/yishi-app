#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Vision
import XCTest

final class YishiTaskWidgetUITests: XCTestCase {
    @MainActor
    func testWidgetChecklistRequiresAnotherTapAfterTheLastStep() {
        continueAfterFailure = false
        let app = widgetApp(language: "en")
        app.launchEnvironment["YISHI_WIDGET_TEST_CHECKLIST"] = "1"
        app.launch()

        let check = app.buttons.matching(identifier: "widget-task-complete")
            .matching(NSPredicate(format: "label == %@", "Check Review the draft")).firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 8))
        activate(check)

        let complete = app.buttons.matching(identifier: "widget-task-complete")
            .matching(NSPredicate(format: "label == %@", "Complete Widget checklist")).firstMatch
        XCTAssertTrue(complete.waitForExistence(timeout: 8))
        capture("Widget checklist after the last step", app: app)
        activate(complete)

        let completed = matchingText("widget-completed-tasks", in: app, equalTo: "Widget checklist")
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
    }

    @MainActor
    func testWidgetStartsAndCompletesInTheAppStore() throws {
        continueAfterFailure = false
        let app = widgetApp(language: "en")
        app.launch()
        let start = app.buttons["widget-task-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        let history = app.staticTexts["widget-focus-history"]
        let oldHistory = textValue(history)
        activate(start)

        let timedTask = app.staticTexts["widget-timed-task"]
        let scheduled = matchingText("widget-timed-seconds", in: app, equalTo: "1500")
        XCTAssertTrue(scheduled.waitForExistence(timeout: 8))
        let title = textValue(timedTask)
        XCTAssertFalse(title.isEmpty)
        XCTAssertNotEqual(title, "Ready")
        XCTAssertFalse(start.exists)
        #if os(iOS)
        XCTAssertTrue(app.images["widget-live-activity"].waitForExistence(timeout: 10))
        #endif
        capture("Widget task focusing", app: app)

        let complete = app.buttons["widget-task-complete"].firstMatch
        XCTAssertTrue(complete.exists)
        activate(complete)
        let completed = app.staticTexts.matching(identifier: "widget-completed-tasks")
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", title, title)).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(textValue(timedTask), "Ready")
        XCTAssertNotEqual(textValue(history), oldHistory)

        app.terminate()
        app.launch()
        XCTAssertTrue(completed.waitForExistence(timeout: 8))
        XCTAssertTrue(textValue(history).contains(title))
        capture("Widget completion persisted after relaunch", app: app)
    }

    #if os(macOS)
    @MainActor
    func testRenderWidgetMatrix() throws {
        let directory = URL(filePath: "/tmp/yishi-evidence/widgets-renders", directoryHint: .isDirectory)
            .appending(component: UUID().uuidString, directoryHint: .isDirectory)
        for language in ["en", "zh-Hans"] {
            let app = widgetApp(language: language)
            let renders = directory.appending(component: language, directoryHint: .isDirectory)
            app.launchEnvironment["YISHI_WIDGET_RENDER_DIRECTORY"] = renders.path
            app.launchEnvironment["YISHI_WIDGET_RENDER_LANGUAGE"] = language
            app.launch()
            let written = matchingText("widget-render-result", in: app, equalTo: "80")
            XCTAssertTrue(written.waitForExistence(timeout: 25), textValue(app.staticTexts["widget-render-result"]))
            let files = try FileManager.default.contentsOfDirectory(at: renders, includingPropertiesForKeys: nil)
            XCTAssertEqual(files.count, 80)
            XCTAssertTrue(try files.allSatisfy { try Data(contentsOf: $0).count > 500 })
            try assertNextUpAlignment(in: renders)
            app.terminate()
        }
        let evidence = XCTAttachment(string: directory.path)
        evidence.name = "Widget screenshots directory"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    @MainActor
    func testRenderWidgetDates() throws {
        let directory = URL(filePath: "/tmp/yishi-evidence/widgets-renders/dates", directoryHint: .isDirectory)
            .appending(component: UUID().uuidString, directoryHint: .isDirectory)
        for language in ["en", "zh-Hans"] {
            let app = widgetApp(language: language)
            let renders = directory.appending(component: language, directoryHint: .isDirectory)
            app.launchEnvironment["YISHI_WIDGET_RENDER_DIRECTORY"] = renders.path
            app.launchEnvironment["YISHI_WIDGET_RENDER_LANGUAGE"] = language
            app.launchEnvironment["YISHI_WIDGET_RENDER_DATES"] = "1"
            app.launch()
            let written = matchingText("widget-render-result", in: app, equalTo: "36")
            XCTAssertTrue(written.waitForExistence(timeout: 25), textValue(app.staticTexts["widget-render-result"]))
            let files = try FileManager.default.contentsOfDirectory(at: renders, includingPropertiesForKeys: nil)
            XCTAssertEqual(files.count, 36)
            for file in files {
                let name = file.deletingPathExtension().lastPathComponent
                let data = try Data(contentsOf: file)
                let image = try XCTUnwrap(NSBitmapImageRep(data: data)?.cgImage, name)
                try assertDateRender(image, name: name, language: language)
                if name.hasPrefix("manualToday-") || name.hasPrefix("resume") {
                    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
                    attachment.name = "Widget dates \(language) \(name)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
            app.terminate()
        }
        let evidence = XCTAttachment(string: directory.path)
        evidence.name = "Widget date renders"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    private func assertNextUpAlignment(in directory: URL) throws {
        for appearance in ["light", "dark"] {
            for state in ["normal", "timing", "later-1", "later-2"] {
                let name = "\(state)-\(appearance)"
                let medium = try WidgetRender(directory: directory, name: "\(name)-nextMedium")
                // This fixture has a shared Today header above both columns.
                let contentRows = 0.20...0.55
                let heading = try XCTUnwrap(medium.firstInkRow(columns: 0.08...0.38, rows: contentRows), name)
                let firstRow = try XCTUnwrap(medium.firstInkRow(columns: 0.57...0.90, rows: contentRows), name)
                XCTAssertLessThanOrEqual(abs(firstRow - heading), 12, "Medium Next Up must align its first later row with the heading: \(name)")

                let large = try WidgetRender(directory: directory, name: "\(name)-nextLarge")
                let divider = try XCTUnwrap(large.listDivider(), name)
                let largeFirstRow = try XCTUnwrap(large.firstInkRow(
                    columns: 0.13...0.72, rows: Double(divider + 1) / Double(large.height)...0.86
                ), name)
                XCTAssertLessThanOrEqual(largeFirstRow - divider, 40, "Large Next Up must start its list below the divider: \(name)")
            }
        }
    }
    #endif

    #if os(iOS)
    @MainActor
    func testRenderWidgetDatesOnIPhone() throws {
        for language in ["en", "zh-Hans"] {
            let app = widgetApp(language: language)
            app.launchEnvironment["YISHI_WIDGET_RENDER_DATES"] = "1"
            app.launchEnvironment["YISHI_WIDGET_RENDER_LANGUAGE"] = language
            app.launch()
            try captureDateFixtures(in: app, language: language)
            app.terminate()
        }
    }

    @MainActor
    private func captureDateFixtures(in app: XCUIApplication, language: String) throws {
        let preview = app.descendants(matching: .any)["widget-date-preview"].firstMatch
        let next = app.buttons["widget-date-next-image"]
        let fixtures = [
            "main", "later", "mixed", "overdue", "overdueToday", "repeating", "manualToday", "resumeToday", "resumeUndated",
        ]
        let names = fixtures.flatMap { fixture in
            ["light", "dark"].flatMap { appearance in
                ["nextMedium", "nextLarge"].map { "\(fixture)-\(appearance)-\($0)" }
            }
        } + ["light", "dark"].flatMap { appearance in
            ["inline", "rectangular"].map { "manualToday-\(appearance)-\($0)" }
        }
        for (index, name) in names.enumerated() {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", name), object: preview)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed, name)
            let screenshot = preview.screenshot()
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = "Widget dates \(language) \(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
            let image = try XCTUnwrap(screenshot.image.cgImage, name)
            try assertDateRender(image, name: name, language: language)
            if index + 1 < names.count { next.tap() }
        }
    }
    #endif

    private func assertDateRender(_ image: CGImage, name: String, language: String) throws {
        let chinese = language == "zh-Hans"
        let dateObservations = try recognizeWidgetText(image, languages: chinese ? ["zh-Hans", "en-US"] : ["en-US"])
        // The task titles are English in both locales. Use the English model for them.
        let titleObservations = chinese ? try recognizeWidgetText(image, languages: ["en-US"]) : dateObservations
        let lines = dateObservations.compactMap { $0.topCandidates(1).first?.string }
        let titleLines = titleObservations.compactMap { $0.topCandidates(1).first?.string }
        let dates = normalizedWidgetText(lines.joined())
        let titles = normalizedWidgetText(titleLines.joined())
        let context = "\(language) \(name): dates \(lines), titles \(titleLines)"
        let later = chinese ? "稍后" : "later"
        let oneLater = later + "1"
        let twoLater = later + "2"
        let hasLaterHeader = dates.contains(oneLater) || dates.contains(twoLater)
        let futureDate = chinese ? "1月6" : "jan6"
        let medium = name.hasSuffix("nextMedium")

        if name.hasPrefix("main-") {
            XCTAssertTrue(titles.contains("undatedreport"), context)
            XCTAssertTrue(titles.contains("evening"), context)
            XCTAssertFalse(hasLaterHeader, context)
        } else if name.hasPrefix("later-") {
            XCTAssertTrue(dates.contains(twoLater), context)
            XCTAssertTrue(titles.contains(medium ? "future" : "futurereport"), context)
            let firstDate = try XCTUnwrap(dates.range(of: futureDate), context)
            let secondDate = try XCTUnwrap(dates.range(of: chinese ? "1月7" : "jan7"), context)
            XCTAssertLessThan(firstDate.lowerBound, secondDate.lowerBound, context)
        } else if name.hasPrefix("mixed-") {
            let main = try XCTUnwrap(widgetTextBounds("undatedreport", in: titleObservations), context)
            let header = try XCTUnwrap(widgetTextBounds(oneLater, in: dateObservations), context)
            let sameRow = max(main.minY, header.minY) <= min(main.maxY, header.maxY)
            if sameRow {
                XCTAssertLessThan(main.minX, header.minX, context)
            } else {
                XCTAssertGreaterThan(main.midY, header.midY, context)
            }
            XCTAssertTrue(dates.contains(futureDate), context)
        } else if name.hasPrefix("overdue-") {
            XCTAssertTrue(titles.contains("latereport"), context)
            XCTAssertTrue(dates.contains(chinese ? "1月4" : "jan4"), context)
            if medium && !chinese {
                XCTAssertFalse(dates.contains("1000am"), context)
            } else {
                let fullStamp = chinese ? "1月4日1000" : "jan41000am"
                let dayLine = lines.first { $0.contains(chinese ? "1月4" : "Jan 4") }
                let timeLine = lines.first { $0.contains("10:00") }
                if let timeLine { XCTAssertEqual(dayLine, timeLine, fullStamp + " " + context) }
            }
            XCTAssertFalse(hasLaterHeader, context)
        } else if name.hasPrefix("overdueToday-") {
            XCTAssertTrue(titles.contains("readma"), context)
            XCTAssertTrue(dates.contains(chinese ? "900" : "900am"), context)
            XCTAssertFalse(hasLaterHeader, context)
            let day = chinese ? "今天" : "today"
            if let dayLine = lines.first(where: {
                let row = $0.lowercased().filter { $0.isLetter || $0.isNumber }
                return row.contains(day) && !row.contains(day + "2")
            }) {
                XCTAssertTrue(dayLine.contains("9:00"), context)
            }
        } else if ["manualToday-", "resume"].contains(where: name.hasPrefix) {
            try assertPriorityRender(titles: titles, dates: dates, name: name, chinese: chinese, context: context)
        } else {
            XCTAssertTrue(titles.contains("reading"), context)
            XCTAssertTrue(dates.contains(oneLater), context)
            XCTAssertTrue(dates.contains(futureDate), context)
        }
    }

    private func recognizeWidgetText(_ image: CGImage, languages: [String]) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = languages
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request.results ?? []
    }

    private func normalizedWidgetText(_ text: String) -> String {
        // Vision can mistake the small header's grain radical for a wood radical.
        let recognized = text.lowercased().replacingOccurrences(of: "梢后", with: "稍后")
        return String(recognized.filter { $0.isLetter || $0.isNumber })
    }

    private func widgetTextBounds(_ text: String, in observations: [VNRecognizedTextObservation]) -> CGRect? {
        observations.first {
            let line = $0.topCandidates(1).first?.string ?? ""
            return normalizedWidgetText(line).contains(text)
        }?.boundingBox
    }

    private func assertPriorityRender(titles: String, dates: String, name: String, chinese: Bool, context: String) throws {
        if name.hasPrefix("resume") {
            XCTAssertEqual(dates.contains(chinese ? "今天2" : "today2"), name.hasPrefix("resumeToday-"), context)
            XCTAssertTrue(titles.contains("resumenote"), context)
            XCTAssertTrue(titles.contains("report"), context)
            return
        }
        XCTAssertTrue(titles.contains("movedfirst"), context)
        if name.hasSuffix("-inline") || name.hasSuffix("-rectangular") { return }
        XCTAssertTrue(dates.contains(chinese ? "今天3" : "today3"), context)
        let previousHero = try XCTUnwrap(titles.range(of: "report"), context)
        let newTask = try XCTUnwrap(titles.range(of: "newtodaytask"), context)
        XCTAssertLessThan(previousHero.lowerBound, newTask.lowerBound, context)
    }

    @MainActor
    private func textValue(_ element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        return element.label
    }

    @MainActor
    private func matchingText(_ id: String, in app: XCUIApplication, equalTo value: String) -> XCUIElement {
        app.staticTexts.matching(identifier: id)
            .matching(NSPredicate(format: "label == %@ OR value == %@", value, value)).firstMatch
    }

    @MainActor
    private func widgetApp(language: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-demo", "--demo-no-animations", "-AppleLanguages", "(\(language))"]
        #if os(macOS)
        app.launchArguments += ["--mac-ui-test", "--mac-ui-test-reset"]
        #endif
        app.launchEnvironment["YISHI_WIDGET_TEST_ID"] = UUID().uuidString
        return app
    }

    @MainActor
    private func activate(_ button: XCUIElement) {
        #if os(macOS)
        button.click()
        #else
        button.tap()
        #endif
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

#if os(macOS)
private struct WidgetRender {
    let bitmap: NSBitmapImageRep
    let background: NSColor

    var height: Int { bitmap.pixelsHigh }

    init(directory: URL, name: String) throws {
        let data = try Data(contentsOf: directory.appending(component: "\(name).png"))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data), name)
        self.bitmap = bitmap
        background = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh - 8)?
            .usingColorSpace(.deviceRGB), name)
    }

    func firstInkRow(columns: ClosedRange<Double>, rows: ClosedRange<Double>) -> Int? {
        let width = Double(bitmap.pixelsWide)
        let columns = Int(columns.lowerBound * width)...Int(columns.upperBound * width)
        let height = Double(height)
        let rows = Int(rows.lowerBound * height)...Int(rows.upperBound * height)
        return rows.first { y in
            columns.lazy.filter { contrast(x: $0, y: y) > 0.24 }.prefix(3).count == 3
        }
    }

    func listDivider() -> Int? {
        let width = bitmap.pixelsWide
        let samples = stride(from: width / 5, through: width * 4 / 5, by: 12)
        return (height * 38 / 100...height * 76 / 100).first { y in
            samples.allSatisfy { contrast(x: $0, y: y) > 0.04 }
        }
    }

    private func contrast(x: Int, y: Int) -> CGFloat {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return 0 }
        return max(abs(color.redComponent - background.redComponent),
                   abs(color.greenComponent - background.greenComponent),
                   abs(color.blueComponent - background.blueComponent))
    }
}
#endif
