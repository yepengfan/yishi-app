import AppKit
import Testing
@testable import YishiCore
@testable import YishiWidgets

@Suite("Today widget when every task is done")
struct TodayAllDoneTests {
    @Test func everyPartOfTheDayHasItsPicture() {
        let names = TodayWidgetTasks.AllDone.DayPart.allCases.map(\.symbolName)
        #expect(names == ["sun.max.fill", "cup.and.saucer.fill", "sun.horizon.fill", "moon.stars.fill"])
        #expect(names.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
    }
}
