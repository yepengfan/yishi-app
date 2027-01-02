import Vision
import XCTest

/// A test made of named steps on one app start. A failed step does not stop the steps after it, its failures name the
/// step, and the next step gets a fresh start.
@MainActor
class YishiStepTestCase: XCTestCase {
    // Static, because `record` is not bound to the main actor and may not send `self` there.
    private static var stepName: String?
    private static var failedInStep = false

    func step(_ name: String, in app: inout XCUIApplication?, start: () -> XCUIApplication, _ body: (XCUIApplication) -> Void) {
        XCTContext.runActivity(named: name) { _ in
            Self.stepName = name
            Self.failedInStep = false
            let running = app ?? start()
            continueAfterFailure = true
            body(running)
            app = Self.failedInStep ? nil : running
            Self.stepName = nil
        }
    }

    nonisolated override func record(_ issue: XCTIssue) {
        var issue = issue
        if Thread.isMainThread {
            let step = MainActor.assumeIsolated {
                Self.failedInStep = true
                return Self.stepName
            }
            if let step { issue.compactDescription = "[\(step)] \(issue.compactDescription)" }
        }
        super.record(issue)
    }
}

/// XCTest looks for an element for the first time after a full second, also when it is already there, which was a
/// quarter of the time of the suites. These two take the place of its methods in this target. They have the same time
/// limit, but look at once and then ten times a second. That full second also hid entrance animations: the buttons of a
/// panel that slides in exist while they move, and a press on them is lost. So the first one also waits until the
/// element stands still, for at most a second. `becomesTrue` does not, so call `waitUntilStill` after it when the next
/// step reads a place or takes a picture.
extension XCUIElement {
    func waitForExistence(timeout: TimeInterval) -> Bool {
        guard becomesTrue(within: timeout, { exists }) else { return false }
        if elementType != .application { waitUntilStill() }
        return true
    }
    func waitForNonExistence(timeout: TimeInterval) -> Bool { becomesTrue(within: timeout) { !exists } }

    func waitUntilStill() {
        var last: CGRect?
        _ = becomesTrue(within: 1) {
            // Unlike `frame`, a snapshot does not fail the test when the element is gone again.
            guard let frame = try? snapshot().frame else { return true }
            defer { last = frame }
            return frame == last
        }
    }

    #if os(iOS)
    /// Presses this button of a system question if the question comes. The system shows it to tests before its entrance
    /// animation ends, and ignores a press until then.
    func answerIfAsked(within timeout: TimeInterval) {
        guard waitForExistence(timeout: timeout) else { return }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        tap()
        XCTAssertTrue(waitForNonExistence(timeout: 5), "The system question stayed open.")
    }
    #endif
}

#if os(macOS)
/// XCTest types other characters through the input source Unicode Hex Input. Without it the app gets wrong letters and
/// XCTest reports nothing. This takes the place of its method, so that no test on the Mac depends on the input sources.
extension XCUIElement {
    func typeText(_ text: String) {
        guard text.unicodeScalars.allSatisfy(\.isASCII) else {
            return XCTFail("A test on the Mac types only ASCII, not \(text). Use `chineseText(_:onMac:)`.")
        }
        self.XCUIAutomation::typeText(text)
    }
}
#endif

/// Chinese text that a test types on iPhone, and the ASCII text that it types on the Mac instead.
func chineseText(_ text: String, onMac ascii: String) -> String {
    #if os(macOS)
    ascii
    #else
    text
    #endif
}

#if os(iOS)
extension XCUIApplication {
    /// The app zooms in when it comes back from the system. Its buttons are there at once, but a tap during the zoom is
    /// lost.
    func letZoomEnd() {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
    }
}
#endif

/// Looks at once and then ten times a second, until the time is over.
@MainActor
func becomesTrue(within timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date(timeIntervalSinceNow: timeout)
    while !condition() {
        guard Date.now < deadline else { return false }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    return true
}

extension XCTestCase {
    /// Keeps a picture of the page. When the app runs in Chinese it also reads the page and fails the test on text that
    /// is English, raw or cut. When the app is dark it fails on a light area. The findings of all pages are reported
    /// together when the test ends, so one bad page does not hide the next one. A page that breaks a rule by
    /// design says so in `allowing`. The check leaves out the keyboard, whose letters are no words.
    @MainActor
    func attachPage(_ name: String, _ app: XCUIApplication, of element: XCUIElement? = nil, allowing: PageCheck.Rule? = nil) {
        #if os(macOS)
        let page = element ?? app.mainTestWindow
        #else
        let page = element ?? app
        #endif
        let screenshot = page.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let isChinese = app.launchArguments.contains("(zh-Hans)")
        let isDark = app.launchArguments.contains("--demo-dark") && allowing != .lightAreas
        guard isChinese || isDark else { return }
        #if os(macOS)
        let image = screenshot.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        let image = screenshot.image.cgImage
        #endif
        guard var image, let snapshot = try? page.snapshot() else {
            return XCTFail("Could not read the page \(name).")
        }
        var size = snapshot.frame.size
        #if os(iOS)
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, keyboard.frame.minY > snapshot.frame.minY {
            let height = min(size.height, keyboard.frame.minY - snapshot.frame.minY)
            let area = CGRect(x: 0, y: 0, width: Double(image.width), height: Double(image.height) * height / size.height)
            image = image.cropping(to: area) ?? image
            size.height = height
        }
        #endif
        // The button for the next keyboard stands outside the keyboard and names it in English.
        let pageFrame = CGRect(origin: snapshot.frame.origin, size: size)
        let texts = isChinese ? PageCheck.texts(in: snapshot, window: pageFrame) : []
        if isChinese { XCTAssertFalse(texts.isEmpty, "The page \(name) has no text.") }
        #if os(iOS)
        let statusBar = isChinese ? PageCheck.statusBar : .zero
        #endif
        PageReport.shared.add(for: self, name: name) { [image, size] reader, titles in
            var problems = isDark ? PageCheck.lightAreas(in: image, points: size) : []
            if isChinese {
                #if os(iOS)
                let image = PageCheck.belowStatusBar(statusBar, in: image, of: pageFrame)
                #endif
                let found = PageCheck.problems(texts: texts, lines: try await reader.lines(in: image), ownTitles: titles)
                problems += found.filter {
                    allowing != .cutText || !($0.hasPrefix("cut text") || $0.hasPrefix("runs out"))
                }
            }
            return problems
        }
    }

    /// Titles that the test writes itself. The page check leaves them alone, like the titles of the demo data.
    @MainActor
    func writesOnPages(_ titles: String...) { PageReport.shared.ownTitles = titles }
}

/// Reads the pictures beside the test, one at a time, and reports when the test ends.
@MainActor
private final class PageReport {
    static let shared = PageReport()
    var ownTitles: [String] = []
    private var pages: [ObjectIdentifier: [Task<[String], Error>]] = [:]
    private let reader = PageReader()

    func add(
        for test: XCTestCase, name: String,
        check: @escaping @Sendable (PageReader, [String]) async throws -> [String]
    ) {
        let id = ObjectIdentifier(test)
        if pages[id] == nil {
            test.addTeardownBlock { @MainActor in
                self.ownTitles = []
                var problems: [String] = []
                for page in self.pages.removeValue(forKey: id) ?? [] { problems += try await page.value }
                XCTAssertTrue(problems.isEmpty, "Page check:\n\(problems.joined(separator: "\n"))")
            }
        }
        let (reader, titles) = (reader, ownTitles)
        pages[id, default: []].append(Task.detached { try await check(reader, titles).map { "\(name): \($0)" } })
    }
}

private actor PageReader {
    func lines(in image: CGImage) throws -> [PageCheck.Line] { try PageCheck.lines(in: image) }
}

enum PageCheck {
    /// `lightAreas` for the replay room, which is painted with daylight, and `cutText` for text with a fixed number of
    /// lines at the largest text size or a row that a swipe moves aside.
    enum Rule: Sendable { case lightAreas, cutText }

    struct Line: Sendable {
        let string: String
        /// False for text that lies half under a bar or a sheet, or half beyond the edge of the picture. Vision reads
        /// other letters there.
        var isClear = true
    }

    struct Text: Sendable, Equatable {
        let string: String
        var isCutByWindow = false
    }

    @MainActor static func texts(in element: any XCUIElementSnapshot, window: CGRect) -> [Text] {
        let hidden: [XCUIElement.ElementType] = [.keyboard, .menuBar, .statusBar, .touchBar, .image, .icon]
        guard !hidden.contains(element.elementType) else { return [] }
        var texts: [Text] = []
        let frame = element.frame
        if !frame.isEmpty, frame.intersects(window) {
            let isCut = element.elementType == .staticText
                && (frame.minX < window.minX - 1 || frame.maxX > window.maxX + 1)
            for string in Set([element.label, element.title, element.placeholderValue ?? "", element.value as? String ?? ""])
            where !string.isEmpty {
                texts.append(Text(string: string, isCutByWindow: isCut))
            }
        }
        return texts + element.children.flatMap { Self.texts(in: $0, window: window) }
    }

    static func lines(in image: CGImage) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { found in
            guard let text = found.topCandidates(1).first else { return nil }
            let box = found.boundingBox
            let touchesEdge = min(box.minY, 1 - box.maxY) < box.height / 4
            return Line(string: text.string, isClear: text.confidence >= 0.5 && !touchesEdge)
        }
    }

    /// Flat light areas of at least 48 by 16 points. The dark palette has none, so one of them is a color that does not
    /// follow the appearance.
    static func lightAreas(in image: CGImage, points: CGSize) -> [String] {
        let (width, height) = (Int(points.width / 4), Int(points.height / 4))
        guard width > 12, height > 4, let bitmap = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return ["the picture is too small to check"] }
        bitmap.interpolationQuality = .high
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = bitmap.data else { return ["the picture has no pixels"] }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        // How many light pixels end here in this row, and how many such rows lie on top of each other.
        var rows = [Int](repeating: 0, count: width)
        for y in 0..<height {
            var run = 0
            for x in 0..<width {
                run = pixels[y * width + x] > 200 ? run + 1 : 0
                rows[x] = run >= 12 ? rows[x] + 1 : 0
                if rows[x] >= 4 { return ["light area in the dark page near (\((x - 6) * 4), \((y - 2) * 4))"] }
            }
        }
        return []
    }

    static func problems(texts: [Text], lines: [Line], ownTitles: [String] = []) -> [String] {
        let titles = (demoTitles + ownTitles).sorted { $0.count > $1.count }
        let titleLetters = titles.map(letters).joined(separator: "|")
        var problems: [String] = []
        for text in texts {
            if text.isCutByWindow { problems.append("runs out of the window: \(text.string)") }
            if text.string.firstMatch(of: /%(\d+\$)?(@|lld|ld|d|f|\.\d+f)/) != nil {
                problems.append("raw text: \(text.string)")
            } else if !englishWords(in: text.string, without: titles, shortest: 2).isEmpty {
                problems.append("English text: \(text.string)")
            }
        }
        for line in lines {
            // The picture shows text that has another accessibility label. Short words are too easy to misread.
            let words = englishWords(in: line.string, without: titles, shortest: 4).filter {
                !titleLetters.contains($0.lowercased())
            }
            if line.isClear, !words.isEmpty { problems.append("English in the picture: \(line.string)") }
            if let start = cutStart(of: line.string, texts: texts, titles: titles.map(letters)) {
                problems.append("cut text: \(start)... in \(line.string)")
            }
        }
        return Array(Set(problems)).sorted()
    }

    private static func englishWords(in text: String, without titles: [String], shortest: Int) -> [String] {
        var rest = text
        for title in titles { rest = rest.replacingOccurrences(of: title, with: " ") }
        return rest.matches(of: /[A-Za-z]+/).map { String($0.output) }.filter {
            $0.count >= shortest && !appWords.contains($0)
        }
    }

    /// The part before an ellipsis, unless it is a long demo title or a label that ends in one by design. Vision
    /// sometimes reads the ellipsis after Chinese text as one period, so a period counts when the label goes on.
    private static func cutStart(of line: String, texts: [Text], titles: [String]) -> String? {
        var plain = line.trimmingCharacters(in: .whitespaces)
        // The dots of a started task follow its due time on the same line. Vision reads them as bullets.
        let dueLine = /(.*(?:\d:\d\d|今天|明天|\d日|每天|每周).*?)\s*[•●][•●○·・（(\s]*/
        if let match = plain.wholeMatch(of: dueLine) { plain = String(match.1) }
        // The row of round dots under a task, which Vision reads as zeros and bullets.
        let dots = plain.count { "0oO•".contains($0) }
        if dots > 1, plain.wholeMatch(of: /[0oO•·.…⋯\s]+/) != nil { return nil }
        let start: String, isCertain: Bool
        if let match = plain.firstMatch(of: /^(.*?)\s*(…|⋯|\.{2,}|·{3,}|•{2,})/) {
            (start, isCertain) = (letters(String(match.1)), true)
        } else if let match = plain.wholeMatch(of: /(.*[\u{4E00}-\u{9FFF}])\s*\./) {
            (start, isCertain) = (letters(String(match.1)), false)
        } else {
            return nil
        }
        // The cut lies in a title when the line ends with the beginning of one, also after words of the app. Vision may
        // misread one letter in four.
        let isInTitle = titles.contains { title in
            guard start.count > 3 else { return title.hasPrefix(start) }
            let wrong = title.count < start.count ? start.count : zip(start, title).count { $0 != $1 }
            return wrong * 4 <= start.count || title.contains(start)
                || (3...20).contains { start.count >= $0 && start.hasSuffix(title.prefix($0)) }
        }
        guard !start.isEmpty, !isInTitle else { return nil }
        let labels = texts.map(\.string)
        // One character or a number says little, because Vision reads a row of dots as zeros. A label has to begin with
        // it and go on.
        if start.count == 1 || start.allSatisfy(\.isNumber) {
            let (whole, longer) = (labels.contains { letters($0) == start }, labels.contains { letters($0).hasPrefix(start) })
            return longer && !whole ? start : nil
        }
        if labels.contains(where: { $0.contains("…") && letters($0).hasSuffix(start) }) { return nil }
        return isCertain || labels.contains { letters($0).contains(start) && !letters($0).hasSuffix(start) } ? start : nil
    }

    private static func letters(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// Names and terms that the Chinese app shows in Latin letters.
    private static let appWords: Set<String> = ["Next", "NEXT", "DDL", "App", "Apple", "Google", "iCloud"]
    /// The name of the development build on Mac, and the Chinese titles of the demo data. People write their own titles, so these may mix languages and be shortened.
    private static let demoTitles = [
        "一事 Dev", "播客精听", "Lex Fridman #442 精听笔记", "Huberman Lab 睡眠节律与昼夜节律", "Acquired NVIDIA 深度专题（上）", "读书",
        "《数据密集型应用系统设计》第 7 章", "《设计心理学》第四章：约束与反馈", "《Staff Engineer》技术路线案例", "《思考，快与慢》第二部分", "《极简主义数字生活》全书复盘",
        "钢琴练习", "肖邦夜曲 Op.9 No.2 左手连奏", "哈农指法 No.12 均匀度慢练", "久石让 Summer 副歌踏板衔接", "健身训练", "上肢推拉核心循环 A",
        "Zone 2 有氧慢跑 40 分钟", "下肢力量与髋关节拉伸", "课程学习", "MIT 6.824 Raft 共识实验 Lab 2B",
        "SwiftUI 26 Liquid Glass WWDC 精讲", "DynamoDB 单表事务与二级索引", "论文精读", "Spanner：全球分布式数据库", "Dynamo：高可用键值存储",
        "Attention Is All You Need 精读复盘", "写作沉淀", "《离线评测闭环实践》草稿", "Apple 原生 Liquid Glass 细节复盘", "英语精听",
        "The Economist 本周科技专题跟读", "BBC 6 Minute English 影子跟读", "技术播客无字幕盲听复述", "写季度复盘报告", "DDIA 第二版", "工作",
        "个人日程", "中国节假日", "晨会 Standup", "产品架构评审会", "一对一沟通", "节假日排班核对", "设计评审", "架构迭代周", "回顾进展并分享后续计划。",
        "整理本季度差旅报销单并附上所有对应的电子发票", "复习数据库事务隔离级别并核对章节中的并发示例", "准备估时功能的离线测试用例并记录预期的评估结果", "季度复盘报告", "收集本季度数据",
        "写初稿", "请同事看一遍", "读自己的写、单调读、一致前缀读，各举一个例子",
        "DynamoDB 单表建模定稿", "编写 AI 估时离线评测脚本", "精读 DDIA 第七章事务隔离", "检查 iOS 27 Liquid Glass 动效细节",
        "整理下一版 CDK 部署权限清单", "确认报销发票并提交审批", "续费域名与检查 SSL 自动续期", "调研 Lambda SnapStart 冷启动数据", "清理桌面与下载目录归档",
        "完成 iOS 灵动岛 Live Activity 验收", "沉淀 Next 设计系统与 SwiftLint 门禁", "午餐", "示例图书馆",
        "整理算法错题本", "回复房东关于续租的邮件", "晨间计划", "复习图的最短路径", "取快递", "给团队写周报", "预订周末晚餐的位子",
        "练习系统设计：短链接服务", "预约牙医", "备份照片到移动硬盘",
        "Skill", "5.2 复制延迟问题", "带上阅读清单和上次会议的笔记。回顾讨论中还没解决的问题，标出想一起讨论的段落，并留些时间一起决定下一次阅读的内容。",
    ]
}

#if os(iOS)
extension PageCheck {
    /// The status bar as the system reports it, or no area while it is hidden.
    @MainActor static var statusBar: CGRect {
        let bar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
        return bar.exists ? bar.frame : .zero
    }

    /// The text of the status bar belongs to the system. It can be a link back to another app in the system language.
    static func belowStatusBar(_ bar: CGRect, in image: CGImage, of page: CGRect) -> CGImage {
        let height = bar.maxY - page.minY
        guard height > 0, height < page.height else { return image }
        let top = Double(image.height) * height / page.height
        return image.cropping(to: CGRect(x: 0, y: top, width: Double(image.width), height: Double(image.height) - top)) ?? image
    }
}
#endif

/// The page check has to fail by itself, so it is tried on bad pages without the app.
final class YishiPageCheckUITests: XCTestCase {
    func testThePageCheckFindsBadTextAndLightAreas() throws {
        func problems(_ strings: [String], picture: [String] = []) -> [String] {
            let lines = picture.map { PageCheck.Line(string: $0) }
            return PageCheck.problems(texts: strings.map { PageCheck.Text(string: $0) }, lines: lines)
        }
        XCTAssertEqual(problems(["专注", "Apple 日历", "精读 DDIA 第七章事务隔离，进行中"], picture: ["专注", "精读 DDIA 第⋯"]), [])
        XCTAssertEqual(problems(["下一步：5.2 复制延迟问题"], picture: ["下一步：5.2 复制…"]), [])
        XCTAssertEqual(problems(["下一步：5.2 复制延迟问题"], picture: ["下一…"]).count, 1)
        XCTAssertEqual(problems([], picture: ["编写 AI 估时离钱评測…"]), [])
        XCTAssertEqual(problems(["剩余 6 轮"], picture: ["9000000…"]), [])
        // Before ten o'clock a time begins with the zero that Vision reads for a round dot.
        XCTAssertEqual(problems(["09:08 结束"], picture: ["0•••.0."]), [])
        XCTAssertEqual(problems(["09:08 结束"], picture: ["0…"]).count, 1)
        XCTAssertEqual(problems(["时间到之后"], picture: ["时."]).count, 1)
        XCTAssertEqual(problems(["In progress"]), ["English text: In progress"])
        XCTAssertEqual(problems(["精读 DDIA 第七章事务隔离, Paused"]).count, 1)
        XCTAssertEqual(problems(["还剩 %lld 分钟"]), ["raw text: 还剩 %lld 分钟"])
        XCTAssertEqual(problems(["进行中"], picture: ["Running"]), ["English in the picture: Running"])
        let cutByWindow = PageCheck.Text(string: "今天", isCutByWindow: true)
        XCTAssertEqual(PageCheck.problems(texts: [cutByWindow], lines: []).count, 1)

        // The same reader as on the pages, on a picture with one cut line.
        let text = "提醒和专注时间设置说明"
        for (width, isCut) in [(420.0, false), (170.0, true)] {
            let lines = try PageCheck.lines(in: XCTUnwrap(picture(of: text, width: width)))
            XCTAssertEqual(problems([text], picture: lines.map(\.string)).contains { $0.hasPrefix("cut text") }, isCut, "\(lines)")
        }
        // A row at the lower edge of the screen, with the stem of its "p" beyond it.
        let row = try XCTUnwrap(picture(of: "调研 Lambda SnapStart 冷启动数据", width: 700))
        XCTAssertEqual(try PageCheck.lines(in: row).map(\.isClear), [true])
        let cutRow = try XCTUnwrap(row.cropping(to: CGRect(x: 0, y: 0, width: 700, height: 42)))
        XCTAssertEqual(try PageCheck.lines(in: cutRow).map(\.isClear), [false])
        let page = CGSize(width: 420, height: 60)
        XCTAssertEqual(try PageCheck.lightAreas(in: XCTUnwrap(picture(of: text, width: 420)), points: page).count, 1)
        XCTAssertEqual(try PageCheck.lightAreas(in: XCTUnwrap(picture(of: text, width: 420, paper: 0)), points: page), [])
    }

    #if os(iOS)
    @MainActor func testThePageCheckReadsRightBelowTheStatusBar() throws {
        let page = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame
        let bar = PageCheck.statusBar
        XCTAssertGreaterThan(bar.height, 0)
        // The link ends with the status bar, and the title of the app begins there.
        let scale = 3.0
        let context = try XCTUnwrap(CGContext(
            data: nil, width: Int(page.width * scale), height: Int(page.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        let edge = (page.height - bar.maxY) * scale
        try context.draw(XCTUnwrap(picture(of: "Calendar", width: 420)), in: CGRect(x: 0, y: edge, width: 420, height: 60))
        try context.draw(XCTUnwrap(picture(of: "Settings", width: 420)), in: CGRect(x: 0, y: edge - 60, width: 420, height: 60))
        let screen = try XCTUnwrap(context.makeImage())

        func problems(in image: CGImage) throws -> [String] {
            try PageCheck.problems(texts: [], lines: PageCheck.lines(in: image))
        }
        let (link, title) = ("English in the picture: Calendar", "English in the picture: Settings")
        XCTAssertEqual(try problems(in: screen), [link, title])
        XCTAssertEqual(try problems(in: PageCheck.belowStatusBar(bar, in: screen, of: page)), [title])
        XCTAssertEqual(try problems(in: PageCheck.belowStatusBar(.zero, in: screen, of: page)), [link, title])
    }
    #endif

    private func picture(of text: String, width: Double, paper: Double = 1) -> CGImage? {
        let height = 60.0
        let context = CGContext(
            data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        guard let context else { return nil }
        context.setFillColor(CGColor(red: paper, green: paper, blue: paper, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, 30, nil)
        let attributes = [kCTFontAttributeName: font] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, attributes),
              let ellipsis = CFAttributedStringCreate(nil, "…" as CFString, attributes),
              let line = CTLineCreateTruncatedLine(
                CTLineCreateWithAttributedString(string), width - 20, .end, CTLineCreateWithAttributedString(ellipsis)
              ) else { return nil }
        context.textPosition = CGPoint(x: 10, y: 20)
        CTLineDraw(line, context)
        return context.makeImage()
    }
}
