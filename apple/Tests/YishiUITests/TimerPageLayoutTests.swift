import CoreGraphics
import Testing
@testable import YishiUI

struct TimerPageLayoutTests {
    @Test(arguments: [CGSize(width: 390, height: 600), CGSize(width: 620, height: 440), CGSize(width: 620, height: 380)])
    func aLongTitleNeverShrinksTheDial(space: CGSize) {
        let short = TimerPageLayout(space: space, target: nil, maxDiameter: 290)
        let long = TimerPageLayout(space: space, target: nil, maxDiameter: 290, wrappedTitleHeight: 50)
        #expect(long.diameter == short.diameter)
        #expect(!short.scrolls)
    }

    @Test func extraLinesTakeFreeSpaceBeforeThePageScrolls() {
        func layout(height: CGFloat, added: CGFloat) -> TimerPageLayout {
            TimerPageLayout(
                space: CGSize(width: 620, height: height), target: nil, maxDiameter: 290, wrappedTitleHeight: added
            )
        }
        #expect(layout(height: 600, added: 50).bottomSpace == 30)
        #expect(!layout(height: 600, added: 50).scrolls)
        #expect(layout(height: 428, added: 19).bottomSpace < 26)
        #expect(!layout(height: 428, added: 19).scrolls)
        #expect(layout(height: 428, added: 60).scrolls)
    }
}
