import SwiftUI
import SwiftData
import AppKit

/// The app's single window content, chosen by one flag.
///
/// `isOnboarded == false` → onboarding, and nothing else. `true` → the main app, and
/// onboarding is gone. Having exactly one window whose *content* switches is what
/// keeps the two from ever being visible together: an earlier version opened
/// onboarding as a second window over the main one, which flashed the main window at
/// launch and let the user dismiss setup to reach an app they hadn't set up.
struct RootView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.modelContext) private var modelContext

    /// Created once per onboarding run so step state survives redraws.
    @StateObject private var onboarding: OnboardingModel

    /// The fixed setup content size, increased by 20% from 820×554 and rounded to
    /// whole points. This must stay in sync with `OnboardingView`.
    private static let onboardingSize = NSSize(width: 984, height: 665)

    /// The main window's initial content size, increased by 20% from 900×600.
    private static let mainSize = NSSize(width: 1080, height: 720)

    init(modelContext: ModelContext? = nil) {
        _onboarding = StateObject(wrappedValue: OnboardingModel(modelContext: modelContext))
    }

    var body: some View {
        Group {
            if appState.isOnboarded {
                MainWindowView()
            } else {
                OnboardingView(model: onboarding)
            }
        }
        .background(WindowAccessor(onResolve: configure))
        .onChange(of: onboarding.isFinished) { _, finished in
            guard finished else { return }
            appState.isOnboarded = true
        }
    }

    /// Applies the window chrome each mode needs.
    ///
    /// Both are done imperatively because SwiftUI's own mechanisms misbehave here: a
    /// `navigationTitle` on the onboarding branch sticks to the window even after the
    /// branch is gone (leaving the app titled "Set Up Voicr" forever), and
    /// `windowResizability(.contentMinSize)` sized the window off the onboarding
    /// content's height — 2700pt at one point, 900 after bounding it.
    private func configure(_ window: NSWindow) {
        if appState.isOnboarded {
            window.styleMask.insert(.resizable)
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            window.titlebarSeparatorStyle = .automatic

            // On a fresh install, onboarding and the app share this NSWindow. Resize
            // only when it still has the exact setup size, so subsequent user sizing
            // is never overwritten by view updates.
            if window.contentView?.frame.size == Self.onboardingSize {
                window.setContentSize(Self.mainSize)
                window.center()
            }
        } else {
            // Setup is a fixed-size, chromeless sheet-like window: the progress markers
            // already say where the user is, so a title is redundant, and there is
            // nothing to gain from resizing a wizard.
            window.styleMask.remove(.resizable)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            // The hairline AppKit draws under the titlebar. A transparent titlebar
            // doesn't remove it — this is the only property that does, and without it
            // the setup window has a stray rule across the top under the traffic lights.
            window.titlebarSeparatorStyle = .none
            // Guarded: this runs on every view update, and re-centring unconditionally
            // would fight the window every redraw.
            if window.contentView?.frame.size != Self.onboardingSize {
                window.setContentSize(Self.onboardingSize)
                window.center()
            }
        }
    }
}
