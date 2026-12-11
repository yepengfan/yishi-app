import Foundation
import Testing
@testable import YishiCore

struct LocalizationTests {
    @Test func minutePluralsFollowTheLanguage() {
        let english = Locale(identifier: "en")
        let chinese = Locale(identifier: "zh-Hans")
        #expect(FocusText.minutes(1, locale: english) == "1 minute")
        #expect(FocusText.minutes(5, locale: english) == "5 minutes")
        #expect(FocusText.minutes(1, locale: chinese) == "1 分钟")
        #expect(FocusText.minutes(5, locale: chinese) == "5 分钟")
    }

    @Test func durationFormattingUsesRegionalUnits() {
        #expect(FocusText.compactMinutes(75, locale: Locale(identifier: "en_US")) == "1h 15m")
        #expect(FocusText.compactMinutes(75, locale: Locale(identifier: "zh_CN")) == "1小时15分钟")
    }

    @Test func queueNamesUseNumericAndPinyinCollation() {
        let english = Locale(identifier: "en")
        let chinese = Locale(identifier: "zh-Hans")
        #expect(BudgetedQueueEngine.compareNames("Book 2", "Book 10", locale: english) == .orderedAscending)
        #expect(BudgetedQueueEngine.compareNames("钢琴", "健身", locale: chinese) == .orderedAscending)
    }
}
