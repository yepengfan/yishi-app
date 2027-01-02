import XCTest

@MainActor
final class YishiFormPlaceholderUITests: XCTestCase {
    func testNewQueueEnglishLight() { verifyNewQueue() }
    func testQueueItemEnglishLight() { verifyQueueItem() }
    func testNewQueueChineseDark() { verifyNewQueue(chinese: true, dark: true) }
    func testQueueItemChineseDark() { verifyQueueItem(chinese: true, dark: true) }

    #if os(iOS)
    func testNewTaskEnglish() { verifyNewTask(chinese: false) }
    func testNewTaskChinese() { verifyNewTask(chinese: true) }
    #endif

    private func verifyNewQueue(chinese: Bool = false, dark: Bool = false) {
        let app = launch(chinese: chinese, dark: dark, tab: "queue")
        activate(app.buttons[chinese ? "新建队列" : "New Queue"].firstMatch)
        let fields = app.textFields
        let name = fields.element(boundBy: 0)
        let firstItem = fields.element(boundBy: 1)
        XCTAssertTrue(firstItem.waitForExistence(timeout: 5), app.debugDescription)
        capture("New Queue", app: app, chinese: chinese, dark: dark)

        let nameHint = chinese ? "例如：读书、论文精读、英语精听" : "For example, Reading or Language Practice"
        let firstItemHint = chinese ? "输入第一本想读的书或第一篇论文" : "Enter your first item"
        assertPlaceholder(nameHint, field: name, in: app)
        assertPlaceholder(firstItemHint, field: firstItem, in: app)
        enter("Weekend reading", into: name)
        enter("Chapter one", into: firstItem)
    }

    private func verifyQueueItem(chinese: Bool = false, dark: Bool = false) {
        let app = launch(chinese: chinese, dark: dark, tab: "queue", openQueue: true)
        let item = app.descendants(matching: .any)
            .matching(identifier: "queue-item-details-B1000021-0000-0000-0000-000000000021").firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        #if os(macOS)
        item.doubleClick()
        #else
        item.tap()
        #endif
        let titleField = app.textFields["queue-item-title"]
        #if os(macOS)
        activate(titleField)
        titleField.typeKey("a", modifierFlags: .command)
        titleField.typeKey(.delete, modifierFlags: [])
        #else
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        // This seeded title fits on the phone, so the trailing tap places the caret after its last character.
        let title = titleField.value as? String ?? ""
        titleField.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        titleField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: title.count))
        #endif

        let notes = app.descendants(matching: .any)["queue-item-notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 5), app.debugDescription)
        capture("Queue Item Details", app: app, chinese: chinese, dark: dark)
        assertPlaceholder(chinese ? "标题" : "Title", field: titleField, in: app)
        assertPlaceholder(chinese ? "备注" : "Notes", field: notes, in: app)
        enter("Reading notes", into: titleField)
        enter("Listen again", into: notes)
    }

    #if os(iOS)
    private func verifyNewTask(chinese: Bool) {
        let app = launch(chinese: chinese, dark: false, tab: "tasks")
        activate(app.buttons[chinese ? "新建任务" : "New Task"].firstMatch)
        let title = app.descendants(matching: .any)["task-detail-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture("New Task", app: app, chinese: chinese, dark: false)
        let hint = chinese ? "想做什么？" : "What do you want to do?"
        assertPlaceholder(hint, field: title, in: app)
        enter("Plan the weekend", into: title)
    }
    #endif

    private func launch(chinese: Bool, dark: Bool, tab: String, openQueue: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--seed-demo", "--demo-tab=\(tab)", dark ? "--demo-dark" : "--demo-light",
            "-AppleLanguages", chinese ? "(zh-Hans)" : "(en)", "-AppleLocale", chinese ? "zh_CN" : "en_AU",
        ]
        if openQueue { app.launchArguments.append("--demo-open-queue-detail") }
        #if os(macOS)
        app.launchMacUITest()
        #else
        app.launchArguments.append("--demo-no-live-activity")
        app.launch()
        #endif
        return app
    }

    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), element.debugDescription)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    private func enter(_ text: String, into field: XCUIElement) {
        activate(field)
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    private func assertPlaceholder(_ hint: String, field: XCUIElement, in app: XCUIApplication) {
        XCTAssertEqual(field.placeholderValue, hint, field.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label == %@", hint)).firstMatch.exists)
    }

    private func capture(_ title: String, app: XCUIApplication, chinese: Bool, dark: Bool) {
        let name = "\(title) - \(chinese ? "zh-Hans" : "en") - \(dark ? "dark" : "light")"
        #if os(macOS)
        let sheet = app.sheets.firstMatch
        attachPage(name, app, of: sheet.exists ? sheet : nil)
        #else
        attachPage(name, app)
        #endif
    }
}

@MainActor
extension XCUIApplication {
    /// The Tasks list: a native `List` on iPhone and iPad, a scroll view on Mac.
    var taskPlanningList: XCUIElement {
        #if os(macOS)
        scrollViews["task-planning-scroll"].firstMatch
        #else
        collectionViews["task-planning-scroll"].firstMatch
        #endif
    }

    /// The highest task row on the Tasks page.
    var firstPlanningRow: XCUIElement {
        buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task-details-"))
            .allElementsBoundByIndex
            .min { $0.frame.minY < $1.frame.minY } ?? buttons["task-details-"].firstMatch
    }

    /// Opens the small New Task sheet and goes on to the full form.
    func openFullNewTaskForm() {
        for identifier in ["task-new", "task-add-more"] {
            let button = buttons[identifier].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing \(identifier)")
            #if os(macOS)
            button.click()
            #else
            button.tap()
            #endif
        }
        XCTAssertTrue(descendants(matching: .any)["task-detail-form"].firstMatch.waitForExistence(timeout: 5))
    }

    var taskDayMenu: XCUIElement { descendants(matching: .any)["task-add-day"].firstMatch }

    /// Chooses an item of a menu in the full form. The names are the English and the Chinese start of the item.
    func choose(_ names: String..., from identifier: String = "task-add-day") {
        let menu = descendants(matching: .any)[identifier].firstMatch
        revealTaskEditorControl(menu)
        #if os(macOS)
        menu.click()
        let start = names.map { NSPredicate(format: "title BEGINSWITH %@", $0) }
        let item = menuItems.matching(NSCompoundPredicate(orPredicateWithSubpredicates: start)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), debugDescription)
        item.click()
        #else
        menu.tap()
        let start = names.map { NSPredicate(format: "label BEGINSWITH %@", $0) }
        let item = collectionViews.buttons.matching(NSCompoundPredicate(orPredicateWithSubpredicates: start)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), debugDescription)
        item.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 3))
        #endif
    }

    func revealTaskEditorControl(_ control: XCUIElement) {
        let form = descendants(matching: .any)["task-detail-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        #if os(macOS)
        let windowFrame = mainTestWindow.frame
        #else
        let windowFrame = frame
        #endif
        for _ in 0..<6 {
            control.waitUntilStill()
            var viewport = form.frame.intersection(windowFrame)
            #if os(iOS)
            let keyboard = keyboards.firstMatch
            if keyboard.exists {
                // Input suggestions can extend above the keyboard accessibility frame.
                viewport.size.height = min(viewport.height, keyboard.frame.minY - 64 - viewport.minY)
            }
            #endif
            viewport = viewport.insetBy(dx: 0, dy: 30)
            let controlFrame = control.exists ? control.frame : .zero
            if viewport.contains(controlFrame), control.isHittableAfterBanner() { return }
            let towardTop = !controlFrame.isEmpty && controlFrame.midY < viewport.midY
            #if os(macOS)
            form.scroll(byDeltaX: 0, deltaY: towardTop ? 180 : -180)
            #else
            let startY = towardTop ? viewport.minY : viewport.maxY
            let endY = towardTop ? viewport.maxY : viewport.minY
            let origin = coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: viewport.midX - windowFrame.minX, dy: startY - windowFrame.minY))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: endY - startY)),
                withVelocity: .slow, thenHoldForDuration: 0.15
            )
            #endif
        }
        XCTFail("Unable to scroll \(control) at \(control.frame) into form \(form.frame) in \(windowFrame)")
    }

    #if os(iOS)
    /// Drags the task list up or down until the element stands still between the header and the bars at the bottom, and
    /// can be tapped. On a busy Mac a list goes on by itself after a drag, also when the finger has rested before it
    /// lifts. So no single drag decides where an element ends. `limit` leaves room for a bar that is not there yet.
    func revealInTaskList(
        _ element: XCUIElement, towardTop: Bool = false, above limit: CGFloat = .infinity,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let list = taskPlanningList
        XCTAssertTrue(list.waitForExistence(timeout: 5), file: file, line: line)
        let bars = [tabBars.firstMatch, buttons["mini-timer-open"].firstMatch]
        let maximum = 10
        let header = navigationBars.firstMatch
        var towardTop = towardTop
        var wasSeen = false
        for drags in 0...maximum {
            element.waitUntilStill()
            let top = max(list.frame.minY, header.exists ? header.frame.maxY : 0)
            let bottom = bars.filter(\.exists).map(\.frame.minY).reduce(min(list.frame.maxY, limit), min)
            let half = (bottom - top) / 2
            var distance = towardTop ? half : -half
            if let frame = try? element.snapshot().frame {
                let isBetween = frame.minY >= top - 1 && frame.maxY <= bottom + 1
                // Right after a scroll, XCTest sometimes finds no hit point for a row that is fully visible.
                if isBetween, becomesTrue(within: 2, { element.exists && element.isHittable }) { return }
                // Go for the middle. Steps of a fixed size can jump over the right place for a tall row again and again.
                let missing = (top + bottom) / 2 - frame.midY
                towardTop = missing > 0
                distance = min(max(abs(missing), 34), half) * (towardTop ? 1 : -1)
                wasSeen = true
            } else if wasSeen {
                // The last drag went past it, and the list has dropped the row.
                towardTop.toggle()
                distance.negate()
                wasSeen = false
            }
            guard drags < maximum else { break }
            // Drag in the leading margin, so the finger cannot press a row or a dot of the radar.
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0))
                .withOffset(CGVector(dx: 0, dy: (top + bottom - distance) / 2 - list.frame.minY))
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Unable to reach \(element) with \(maximum) drags.\n\(debugDescription)", file: file, line: line)
    }
    #endif
}

@MainActor
extension XCUIElement {
    /// `isHittable`, but on Mac this waits up to 10 seconds. A system banner, such as the one for newly connected
    /// AirPods, can cover a control for about 4 seconds.
    func isHittableAfterBanner() -> Bool {
        #if os(macOS)
        return becomesTrue(within: 10) { exists && isHittable }
        #else
        return isHittable
        #endif
    }

    func assertHittable(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(isHittableAfterBanner(), "Unable to reach \(self). \(message)", file: file, line: line)
    }

    #if os(macOS)
    /// Tells a covered element inside `list`, which waits, from one that `list` still has to scroll into view.
    func isHittable(in list: XCUIElement) -> Bool {
        guard exists else { return false }
        return list.frame.contains(frame) ? isHittableAfterBanner() : isHittable
    }
    #endif
}
