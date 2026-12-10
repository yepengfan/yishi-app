#if os(macOS)
import AppKit
import SwiftUI

/// Observes wheel events over the dial without intercepting SwiftUI's mouse drag.
struct FocusDialScrollView: NSViewRepresentable {
    let onScroll: (Double, Bool) -> Void

    func makeNSView(context: Context) -> ScrollTarget {
        ScrollTarget()
    }

    func updateNSView(_ view: ScrollTarget, context: Context) {
        view.onScroll = onScroll
    }

    final class ScrollTarget: NSView {
        var onScroll: ((Double, Bool) -> Void)?
        private var monitor: Any?
        private var lastWheelTime: TimeInterval = 0

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            super.viewWillMove(toWindow: newWindow)
            if newWindow != nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    self?.consume(event) == true ? nil : event
                }
            }
        }

        private func consume(_ event: NSEvent) -> Bool {
            guard let window, event.window == window, window.attachedSheet == nil,
                  !isHiddenOrHasHiddenAncestor else { return false }
            let point = convert(event.locationInWindow, from: nil)
            guard hypot(point.x - bounds.midX, point.y - bounds.midY) <= bounds.width / 2 else { return false }
            guard event.momentumPhase.isEmpty else { return true }

            let reset = event.hasPreciseScrollingDeltas
                && (event.phase.contains(.began) || event.timestamp - lastWheelTime > 0.25)
            lastWheelTime = event.timestamp
            let delta = event.scrollingDeltaY
            if delta != 0 {
                let minutes = event.hasPreciseScrollingDeltas ? -delta / 12 : (delta < 0 ? 1.0 : -1.0)
                onScroll?(minutes, reset)
            }
            return true
        }
    }
}

#endif
