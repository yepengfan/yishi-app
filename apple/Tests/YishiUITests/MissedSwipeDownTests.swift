import CoreGraphics
import Foundation
import Testing
@testable import YishiUI

struct MissedSwipeDownTests {
    /// The reports of a swipe at three times the usual speed in the simulator. iOS lost it every time.
    @Test func theSwipeThatIOSLostClosesThePage() {
        var swipe = MissedSwipeDown(from: CGPoint(x: 201, y: 171), at: 0)
        for (milliseconds, y) in [(99, 204), (116, 245), (132, 287), (149, 330), (165, 368), (182, 397), (199, 398)] {
            swipe.move(to: CGPoint(x: 201, y: y), at: Double(milliseconds) / 1000)
        }
        #expect(swipe.closesPage)
    }

    /// Points down and points per second at the lift. iOS closed the page with each of these once it had begun.
    @Test(arguments: [(170.0, 116.0), (150, 228), (115, 520), (100, 788), (80, 1122), (70, 1564), (180, 268)])
    func aSwipeLongOrFastEnoughForIOSClosesThePage(down: Double, speed: Double) {
        #expect(swipe(down: down, speed: speed).closesPage)
    }

    /// iOS began with these and kept the page open.
    @Test(arguments: [(140.0, 192.0), (130, 245), (110, 268), (90, 280), (85, 754), (70, 636)])
    func aSwipeTooShortOrTooSlowForIOSKeepsThePage(down: Double, speed: Double) {
        #expect(!swipe(down: down, speed: speed).closesPage)
    }

    @Test func aTapThatSlipsKeepsThePage() {
        #expect(!MissedSwipeDown(from: .zero, at: 0).closesPage)
        #expect(!swipe(down: 12, speed: 300).closesPage)
        #expect(!swipe(down: 36, speed: 540).closesPage)
    }

    /// iOS took a swipe at 22.5 degrees from straight down and refused it at 25.
    @Test(arguments: [(0.0, true), (20, true), (-20, true), (25, false), (-25, false), (35, false), (90, false), (180, false)])
    func onlyASwipeMostlyDownCloses(degrees: Double, closes: Bool) {
        let angle = degrees * .pi / 180
        let swipe = swipe(down: 227 * cos(angle), aside: 227 * sin(angle), speed: 1400 * cos(angle))
        #expect(swipe.pointsDown == closes)
        #expect(swipe.closesPage == closes)
    }

    @Test func aFingerThatTurnsBackUpKeepsThePage() {
        var swipe = swipe(down: 300, speed: 1400)
        #expect(swipe.closesPage)
        swipe.move(to: CGPoint(x: 0, y: 280), at: 1.02)
        swipe.move(to: CGPoint(x: 0, y: 260), at: 1.04)
        #expect(!swipe.closesPage)
    }

    /// One large first movement and then two steps at the speed of the lift, which comes after a second.
    private func swipe(down: Double, aside: Double = 0, speed: Double) -> MissedSwipeDown {
        var swipe = MissedSwipeDown(from: .zero, at: 0)
        for step in [2.0, 1, 0] {
            let seconds = step / 60
            let y = down - speed * seconds
            swipe.move(to: CGPoint(x: down == 0 ? aside : aside * y / down, y: y), at: 1 - seconds)
        }
        return swipe
    }
}
