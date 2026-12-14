import SwiftUI
import AppKit

/// Reports the `NSWindow` hosting a SwiftUI view, once it exists.
///
/// Needed because the main window is a `WindowGroup`, which gives no handle to its
/// window — and it can't be found by title either: `navigationTitle` overwrites
/// `window.title` with the selected tab's name, so a title match works only until
/// the user navigates. With a real reference the app can hide the window during
/// onboarding and bring it back afterwards.
struct WindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ view: NSView, context: Context) {
        // `view.window` is nil during `makeNSView`; it's set by the time the view
        // has been added to the hierarchy, so resolve on the next tick.
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            onResolve(window)
        }
    }
}
