import Foundation
import SwiftUI
import Testing
@testable import YishiUI

@MainActor
@Suite("Sleep settings")
struct SleepSettingsTests {
    @Test(arguments: [0, 90, 1_380, 1_439])
    func theTimePickerKeepsWallClockMinutes(minutes: Int) {
        var stored = minutes
        let time = SleepSettingsSection.date(Binding { stored } set: { stored = $0 })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let shown = calendar.dateComponents([.hour, .minute], from: time.wrappedValue)
        #expect((shown.hour ?? 0) * 60 + (shown.minute ?? 0) == minutes)
        time.wrappedValue = time.wrappedValue.addingTimeInterval(0.4)
        #expect(stored == minutes)
        time.wrappedValue = calendar.startOfDay(for: time.wrappedValue).addingTimeInterval(6.5 * 3_600)
        #expect(stored == 390)
    }
}
