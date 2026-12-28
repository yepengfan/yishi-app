#if os(iOS)
import SwiftUI
import UIKit

extension View {
    /// Keeps the sheet of this view open while `isPrevented`, and reports when a person tries to pull it down.
    func onSheetPullDown(isPrevented: Bool, perform action: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(isPrevented)
            .background { SheetSwipeObserver(onAttempt: action).accessibilityHidden(true) }
    }
}

/// SwiftUI can keep a sheet open but does not say that a person tried to pull it down. UIKit does.
private struct SheetSwipeObserver: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.forwarder.onAttempt = onAttempt
        controller.observeSheet()
    }

    final class Controller: UIViewController {
        let forwarder = Forwarder()

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            observeSheet()
        }

        func observeSheet() {
            var top: UIViewController = self
            while let parent = top.parent { top = parent }
            guard top.presentingViewController != nil, let sheet = top.presentationController,
                  sheet.delegate !== forwarder else { return }
            forwarder.next = sheet.delegate
            sheet.delegate = forwarder
        }
    }

    /// Passes everything on to SwiftUI's own delegate, which keeps the binding of the sheet right.
    final class Forwarder: NSObject, UIAdaptivePresentationControllerDelegate {
        var onAttempt: () -> Void = {}
        // UIKit asks for it on the main thread only.
        nonisolated(unsafe) weak var next: (any UIAdaptivePresentationControllerDelegate)?

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            next?.presentationControllerDidAttemptToDismiss?(presentationController)
            onAttempt()
        }

        nonisolated override func responds(to selector: Selector?) -> Bool {
            super.responds(to: selector) || next?.responds(to: selector) == true
        }

        nonisolated override func forwardingTarget(for selector: Selector?) -> Any? { next }
    }
}
#endif
