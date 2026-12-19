import Foundation
import Testing
@testable import YishiUI

struct ScheduleFormattingTests {
    @Test(arguments: ["en_AU", "zh_CN"])
    func noCalendarTimeUsesMinutes(localeIdentifier: String) {
        let locale = Locale(identifier: localeIdentifier)
        let expected = Duration.seconds(0).formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
        #expect(ScheduleFormatting.calendarDuration(0, locale: locale) == expected)
    }
}
