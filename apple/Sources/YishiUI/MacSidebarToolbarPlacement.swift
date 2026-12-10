#if os(macOS)
import AppKit
import SwiftUI

/// Moves the split view's system toggle across the native tracking separator.
struct MacSidebarToolbarPlacement: NSViewRepresentable {
    let inDetail: Bool

    func makeNSView(context: Context) -> Anchor {
        Anchor()
    }

    func updateNSView(_ nsView: Anchor, context: Context) {
        nsView.inDetail = inDetail
        nsView.scheduleUpdate()
    }

    final class Anchor: NSView {
        var inDetail = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scheduleUpdate()
        }

        func scheduleUpdate() {
            DispatchQueue.main.async { [weak self] in
                self?.updatePlacement()
            }
        }

        private func updatePlacement() {
            guard let toolbar = window?.toolbar else { return }
            // Reinsert SwiftUI's existing item so the system keeps its action and validation.
            let toggle = NSToolbarItem.Identifier("com.apple.SwiftUI.navigationSplitView.toggleSidebar")
            guard let current = toolbar.items.firstIndex(where: { $0.itemIdentifier == toggle }),
                  let separator = toolbar.items.firstIndex(where: { $0 is NSTrackingSeparatorToolbarItem }),
                  (current > separator) != inDetail else { return }
            toolbar.removeItem(at: current)
            toolbar.insertItem(withItemIdentifier: toggle, at: separator)
        }
    }
}
#endif
