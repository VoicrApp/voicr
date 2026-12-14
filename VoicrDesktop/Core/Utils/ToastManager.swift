import AppKit
import SwiftUI
import Combine

// MARK: - Toast Mode

enum ToastMode: Equatable {
    case copied(text: String)
    case notCopied(text: String)
    case noteSaved(text: String)
}

// MARK: - View Model

@MainActor
final class DictationPanelViewModel: ObservableObject {
    @Published var state: DictationPanelState
    @Published var isHovered = false
    @Published private(set) var levels = LevelHistory()
    /// When the current listening stage began; drives the elapsed timer.
    @Published private(set) var listeningStartedAt = Date()

    var onClose: (() -> Void)?
    /// Reports the card's laid-out height so the window can follow it.
    var onHeightChange: ((CGFloat) -> Void)?

    private var levelTask: Task<Void, Never>?

    init(state: DictationPanelState) {
        self.state = state
    }

    func close() {
        onClose?()
    }

    /// Resets the timer and waveform and, when a provider is given, polls it
    /// about every 50 ms until `stopListening()`.
    func beginListening(levelProvider: (@Sendable () async -> Float)?) {
        stopListening()
        levels.reset()
        listeningStartedAt = Date()
        guard let levelProvider else { return }
        levelTask = Task { [weak self] in
            while !Task.isCancelled {
                let level = await levelProvider()
                guard !Task.isCancelled, let self else { return }
                self.levels.append(level)
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    func stopListening() {
        levelTask?.cancel()
        levelTask = nil
    }
}

// MARK: - Key-capable Panel

private class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - Toast Manager

/// Owns the top-right dictation panel: one window that lives for the whole
/// dictation and changes state in place (see `DictationPanelState`).
@MainActor
final class ToastManager: DictationPanelPresenting {
    static let shared = ToastManager()

    var levelProvider: (@Sendable () async -> Float)?

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var shrinkTask: Task<Void, Never>?
    private var hoverCancellable: AnyCancellable?
    private var viewModel: DictationPanelViewModel?
    private let screenMargin: CGFloat = 16
    private let maxPanelHeight: CGFloat = 420

    private init() {}

    // MARK: Introspection (testing only, not for production callers)

    var currentState: DictationPanelState? { viewModel?.state }
    var hasScheduledDismiss: Bool { dismissTask != nil }
    var isAcceptingMouseEvents: Bool { !(panel?.ignoresMouseEvents ?? true) }
    /// Testing only.
    var isPanelKey: Bool { panel?.isKeyWindow ?? false }
    /// Testing only.
    var panelForTesting: NSPanel? { panel }

    // MARK: Public API

    /// Shortcut to the final result. Kept for existing callers.
    func show(mode: ToastMode) {
        update(.final(mode))
    }

    func update(_ state: DictationPanelState) {
        if let viewModel, panel != nil {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                viewModel.state = state
            }
        } else {
            present(state)
        }
        apply(state)
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        shrinkTask?.cancel()
        shrinkTask = nil
        hoverCancellable?.cancel()
        hoverCancellable = nil
        viewModel?.stopListening()
        // A fading panel must not affect a newly presented one.
        viewModel?.onClose = nil
        viewModel?.onHeightChange = nil
        viewModel = nil

        guard let panel = panel else { return }
        self.panel = nil
        panel.ignoresMouseEvents = true

        // Scale out
        if let layer = panel.contentView?.layer {
            let scaleAnim = CABasicAnimation(keyPath: "transform")
            scaleAnim.fromValue = CATransform3DIdentity
            scaleAnim.toValue = CATransform3DMakeScale(0.95, 0.95, 1)
            scaleAnim.duration = 0.2
            scaleAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 1, 1)
            scaleAnim.fillMode = .forwards
            scaleAnim.isRemovedOnCompletion = false
            layer.add(scaleAnim, forKey: "scaleOut")
        }

        // Fade out
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 1, 1)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    // MARK: State policy

    /// Applies the per-state rules: mouse handling, waveform polling, timers.
    private func apply(_ state: DictationPanelState) {
        guard let panel, let viewModel else { return }

        panel.ignoresMouseEvents = !state.isInteractive
        if !state.isInteractive {
            viewModel.isHovered = false
            // Give up key status so the next paste goes to the user's app.
            // orderFront never makes a window key.
            if panel.isKeyWindow {
                panel.orderOut(nil)
                panel.orderFront(nil)
            }
        }

        if case .listening = state {
            viewModel.beginListening(levelProvider: levelProvider)
        } else {
            viewModel.stopListening()
        }

        if let delay = state.autoDismissDelay {
            scheduleDismiss(delay: delay)
        } else {
            dismissTask?.cancel()
            dismissTask = nil
        }
    }

    // MARK: Window

    private func present(_ state: DictationPanelState) {
        let vm = DictationPanelViewModel(state: state)
        vm.onClose = { [weak self] in
            self?.dismiss()
        }
        vm.onHeightChange = { [weak self] height in
            // Defer: resizing the window from inside SwiftUI's layout pass
            // re-enters layout and can loop.
            Task { @MainActor [weak self] in
                self?.resize(toContentHeight: height)
            }
        }
        self.viewModel = vm

        let hostingView = NSHostingView(rootView: DictationPanelView(viewModel: vm))
        // Measure before dropping sizingOptions (it reports 0 afterwards).
        let fittingSize = hostingView.fittingSize
        // The window follows the card via `resize(toContentHeight:)`; the hosting
        // view keeps a fixed size and never drives window constraints.
        hostingView.sizingOptions = []

        let panel = KeyablePanel(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = !state.isInteractive

        let panelWidth = DictationPanelView.width
        let panelHeight = min(fittingSize.height, maxPanelHeight)

        // The hosting view has a fixed height (maxPanelHeight) and is pinned to
        // the top of a plain container; only the window is resized. The card is
        // top-aligned inside it, so the window can lag behind when shrinking.
        let container = NSView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight))
        container.wantsLayer = true
        hostingView.frame = NSRect(x: 0, y: panelHeight - maxPanelHeight,
                                   width: panelWidth, height: maxPanelHeight)
        hostingView.autoresizingMask = [.minYMargin]
        container.addSubview(hostingView)
        panel.contentView = container

        // Position top-right of main screen
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.maxX - panelWidth - screenMargin
            let y = screenFrame.maxY - panelHeight - screenMargin
            panel.setFrame(NSRect(x: x, y: y, width: panelWidth, height: panelHeight), display: true)
        }

        // Scale the card-sized container (same layer `dismiss()` scales out), not
        // the fixed-height hosting view, so the pivot stays at the card's centre.
        container.wantsLayer = true
        let scaleLayer = container.layer
        panel.alphaValue = 0
        scaleLayer?.setAffineTransform(CGAffineTransform(scaleX: 0.95, y: 0.95))
        panel.orderFront(nil)

        // Scale in
        let scaleAnim = CASpringAnimation(keyPath: "transform")
        scaleAnim.fromValue = CATransform3DMakeScale(0.95, 0.95, 1)
        scaleAnim.toValue = CATransform3DIdentity
        scaleAnim.mass = 1
        scaleAnim.stiffness = 300
        scaleAnim.damping = 25
        scaleAnim.duration = scaleAnim.settlingDuration
        scaleAnim.fillMode = .forwards
        scaleAnim.isRemovedOnCompletion = true
        scaleLayer?.setAffineTransform(.identity)
        scaleLayer?.add(scaleAnim, forKey: "scaleIn")

        // Fade in
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        self.panel = panel

        // Hover only matters once the result is interactive: hovering pauses
        // the auto-dismiss and makes the panel key so text selection works.
        hoverCancellable = vm.$isHovered
            .removeDuplicates()
            .sink { [weak self] isHovered in
                guard let self, let viewModel = self.viewModel,
                      viewModel.state.isInteractive else { return }
                if isHovered {
                    self.dismissTask?.cancel()
                    self.dismissTask = nil
                    self.panel?.makeKey()
                } else if self.panel != nil {
                    self.scheduleDismiss(delay: 2.0)
                }
            }
    }

    /// Keeps the top edge fixed and follows the card's height. Growing happens
    /// immediately so SwiftUI's own height animation is never clipped;
    /// shrinking waits for that animation to finish (the card is top-aligned,
    /// so the extra transparent space below it is invisible meanwhile).
    private func resize(toContentHeight height: CGFloat) {
        guard let panel, height > 0 else { return }
        let target = min(height, maxPanelHeight)
        let current = panel.frame

        // Cancel first: a pending shrink must not fire after the content grew back.
        shrinkTask?.cancel()
        shrinkTask = nil
        guard abs(current.height - target) > 0.5 else { return }

        let apply = { [weak panel] in
            guard let panel else { return }
            var frame = panel.frame
            let top = frame.maxY
            frame.size.height = target
            frame.origin.y = top - target
            panel.setFrame(frame, display: true)
        }
        if target > current.height {
            apply()
        } else {
            shrinkTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, self?.panel != nil else { return }
                apply()
            }
        }
    }

    private func scheduleDismiss(delay: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}
