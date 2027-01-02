import CoreGraphics
import Foundation

/// iOS closes the zoomed timer page with a swipe down, but it does not begin when the first movement it sees is large,
/// as in a fast swipe. The page then closes when the finger lifts. Once iOS begins with every swipe, delete this file
/// and its line in `YishiRootView`.
struct MissedSwipeDown {
    private struct Report {
        let position: CGPoint
        let time: TimeInterval
    }

    let start: CGPoint
    private var reports: [Report]

    init(from position: CGPoint, at time: TimeInterval) {
        start = position
        reports = [Report(position: position, time: time)]
    }

    mutating func move(to position: CGPoint, at time: TimeInterval) {
        reports = reports.suffix(2) + [Report(position: position, time: time)]
    }

    /// iOS refuses a swipe that is more than about 23 degrees from straight down.
    var pointsDown: Bool { down > 0 && abs(end.x - start.x) <= down * 0.4 }

    /// iOS closes the page from about 160 points, and counts a tenth of a second at the speed of the lift as way too.
    var closesPage: Bool { pointsDown && speedDown > 0 && down + speedDown * 0.1 >= 165 }

    var distance: CGFloat { hypot(end.x - start.x, end.y - start.y) }

    private var end: CGPoint { reports.last?.position ?? start }
    private var down: CGFloat { end.y - start.y }

    /// Weighs the last two steps as `UIPanGestureRecognizer` does, because a finger often stops just before it lifts.
    private var speedDown: CGFloat {
        let steps = zip(reports, reports.dropFirst()).map { from, to in
            (to.position.y - from.position.y) / max(to.time - from.time, 0.001)
        }
        guard let last = steps.last else { return 0 }
        return steps.count == 1 ? last : steps[0] * 0.8 + last * 0.2
    }
}

#if os(iOS)
import SwiftUI
import UIKit

extension View {
    /// Does what the button of the page does.
    func closesOnMissedSwipeDown(_ close: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).gesture(MissedSwipeDownGesture(close: close))
    }
}

private struct MissedSwipeDownGesture: UIGestureRecognizerRepresentable {
    let close: () -> Void

    func makeUIGestureRecognizer(context: Context) -> MissedSwipeDownRecognizer {
        let recognizer = MissedSwipeDownRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesEnded = false
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: MissedSwipeDownRecognizer, context: Context) {
        if recognizer.state == .ended, recognizer.swipe?.closesPage == true { close() }
    }
}

/// A pan that begins only when the swipe is enough to close the page, long after iOS has decided. A button under the
/// finger then loses its press, as it does when iOS begins. A gesture that begins earlier stops this one: iOS when it
/// moves the page with the finger, or the dial when it turns.
private final class MissedSwipeDownRecognizer: UIPanGestureRecognizer {
    private(set) var swipe: MissedSwipeDown?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard swipe == nil, touches.count == 1, let touch = touches.first, !touch.isInScrolledView else {
            state = state == .possible ? .failed : .cancelled
            return
        }
        swipe = MissedSwipeDown(from: touch.location(in: nil), at: touch.timestamp)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let isFirstMovement = swipe.map({ $0.distance < 10 }) else { return }
        swipe?.move(to: touch.location(in: nil), at: touch.timestamp)
        // iOS decides the direction at the first movement of 10 points too.
        if isFirstMovement, let swipe, swipe.distance >= 10, !swipe.pointsDown {
            state = .failed
        } else if state != .possible || swipe?.closesPage == true {
            super.touchesMoved(touches, with: event)
        }
    }

    override func reset() {
        super.reset()
        swipe = nil
    }

    /// Two gestures do not count: the press of a button, which begins before the finger moves, and the scroll view of a
    /// page with a large text size, where a pull down at the top closes the page.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
        guard let swipe, !(other.view is UIScrollView) else { return false }
        let position = other.location(in: nil)
        return hypot(position.x - swipe.start.x, position.y - swipe.start.y) > 1
    }
}

private extension UITouch {
    var isInScrolledView: Bool {
        sequence(first: view, next: { $0?.superview }).contains { view in
            guard let scroll = view as? UIScrollView else { return false }
            return scroll.contentOffset.y > 1 - scroll.adjustedContentInset.top
        }
    }
}
#endif
