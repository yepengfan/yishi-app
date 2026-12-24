#if os(macOS)
import AppKit
import SwiftUI

/// Reports whether any part of the window is on screen. SwiftUI's scene phase stays active behind other windows.
struct WindowVisibilityReader: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> Reader { Reader { isVisible = $0 } }
    func updateNSView(_ view: Reader, context: Context) {}

    final class Reader: NSView {
        private let onChange: (Bool) -> Void

        init(onChange: @escaping (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            let name = NSWindow.didChangeOcclusionStateNotification
            NotificationCenter.default.removeObserver(self, name: name, object: window)
            guard let newWindow else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged), name: name, object: newWindow)
        }

        @objc
        private func occlusionChanged() {
            guard let window else { return }
            onChange(window.occlusionState.contains(.visible))
        }
    }
}
#endif
