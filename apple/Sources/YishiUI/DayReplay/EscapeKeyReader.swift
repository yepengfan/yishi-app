#if os(macOS)
import AppKit
import SwiftUI

/// Hears Escape before the focused view does. For about a second after Space, the sidebar list takes Escape to
/// end its search by typing, and a keyboard shortcut never gets it.
struct EscapeKeyReader: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Reader { Reader() }
    func updateNSView(_ view: Reader, context: Context) { view.action = action }

    final class Reader: NSView {
        var action: (() -> Void)?
        private var monitor: Any?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            super.viewWillMove(toWindow: newWindow)
            guard newWindow != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.consume(event) == true ? nil : event
            }
        }

        private func consume(_ event: NSEvent) -> Bool {
            guard let window, event.window == window, window.attachedSheet == nil, !isHiddenOrHasHiddenAncestor,
                  event.charactersIgnoringModifiers == "\u{1B}",
                  event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else { return false }
            if !event.isARepeat { action?() }
            return true
        }
    }
}
#endif
