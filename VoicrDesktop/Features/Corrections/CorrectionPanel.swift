import AppKit
import SwiftUI
import SwiftData

/// NSPanel subclass that can become key to receive keyboard events
private class KeyablePanel: NSPanel {
    var onResignKey: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}

/// Manages the floating Spotlight-like correction picker panel
@MainActor
class CorrectionPanel {
    static let shared = CorrectionPanel()

    private(set) var isVisible = false
    private var panel: NSPanel?
    private var hostingView: NSHostingView<AnyView>?
    private var localMonitor: Any?
    private var globalMouseMonitor: Any?
    private var keyMonitor: Any?
    private var globalKeyMonitor: Any?

    // Callback when user picks a correction
    var onCorrectionSelected: ((Correction) -> Void)?
    var onDismiss: (() -> Void)?

    // State for keyboard navigation
    private var selectedIndex = 0
    private var currentCorrections: [Correction] = []

    private init() {}

    private func animateIn(_ panel: NSPanel) {
        guard let layer = panel.contentView?.layer else {
            panel.alphaValue = 1
            panel.orderFront(nil)
            panel.makeKey()
            return
        }

        // Start state: scaled down + transparent
        panel.alphaValue = 0
        layer.setAffineTransform(CGAffineTransform(scaleX: 0.90, y: 0.90))
        panel.orderFront(nil)
        panel.makeKey()

        // Scale with spring animation
        let scaleAnim = CASpringAnimation(keyPath: "transform")
        scaleAnim.fromValue = CATransform3DMakeScale(0.90, 0.90, 1)
        scaleAnim.toValue = CATransform3DIdentity
        scaleAnim.mass = 1
        scaleAnim.stiffness = 300
        scaleAnim.damping = 22
        scaleAnim.duration = scaleAnim.settlingDuration
        scaleAnim.fillMode = .forwards
        scaleAnim.isRemovedOnCompletion = true
        layer.setAffineTransform(.identity)
        layer.add(scaleAnim, forKey: "scaleIn")

        // Fade in
        let fadeAnim = CABasicAnimation(keyPath: "opacity")
        fadeAnim.fromValue = 0
        fadeAnim.toValue = 1
        fadeAnim.duration = 0.12
        fadeAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fadeAnim.fillMode = .forwards
        fadeAnim.isRemovedOnCompletion = true
        panel.alphaValue = 1

        // Apply fade to the panel's own backing layer
        if let panelLayer = panel.contentView?.superview?.layer {
            panelLayer.add(fadeAnim, forKey: "fadeIn")
        } else {
            layer.add(fadeAnim, forKey: "fadeIn")
        }
    }

    private func animateOut(_ panel: NSPanel, completion: @escaping () -> Void) {
        guard let layer = panel.contentView?.layer else {
            panel.close()
            completion()
            return
        }

        let duration: CFTimeInterval = 0.15

        // Scale down
        let scaleAnim = CABasicAnimation(keyPath: "transform")
        scaleAnim.fromValue = CATransform3DIdentity
        scaleAnim.toValue = CATransform3DMakeScale(0.90, 0.90, 1)
        scaleAnim.duration = duration
        scaleAnim.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 1, 1)
        scaleAnim.fillMode = .forwards
        scaleAnim.isRemovedOnCompletion = false
        layer.add(scaleAnim, forKey: "scaleOut")

        // Fade out
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 1, 1)
            panel.animator().alphaValue = 0
        }, completionHandler: completion)
    }

    func show(corrections: [Correction]) {
        // Dismiss any existing panel
        dismiss()

        let panelContent = CorrectionPickerView(
            corrections: corrections,
            selectedIndex: 0,
            onSelect: { [weak self] correction in
                self?.onCorrectionSelected?(correction)
            },
            onCancel: { [weak self] in
                self?.onDismiss?()
                self?.dismiss()
            }
        )

        let hosting = NSHostingView(rootView: AnyView(panelContent))

        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 0),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting

        // Size to fit content + padding for shadow
        let headerHeight: CGFloat = 40
        let rowHeight: CGFloat = 40
        let contentHeight = min(headerHeight + CGFloat(corrections.count) * rowHeight + 16, 500)
        let shadowPadding: CGFloat = 40
        panel.setContentSize(NSSize(width: 380 + shadowPadding * 2, height: contentHeight + shadowPadding * 2))

        // Center on screen
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let panelFrame = panel.frame
            let x = screenFrame.midX - panelFrame.width / 2
            let y = screenFrame.midY - panelFrame.height / 2 + 100
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        self.panel = panel
        self.hostingView = hosting
        installFocusDismissal(for: panel)

        animateIn(panel)
        isVisible = true

        self.selectedIndex = 0
        self.currentCorrections = corrections

        // Monitor keyboard (local — swallows events)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            switch event.keyCode {
            case 53: // Esc
                self.onDismiss?()
                self.dismiss()
                return nil
            case 126: // Up arrow
                if self.selectedIndex > 0 {
                    self.selectedIndex -= 1
                    self.updatePickerSelection()
                }
                return nil
            case 125: // Down arrow
                if self.selectedIndex < self.currentCorrections.count - 1 {
                    self.selectedIndex += 1
                    self.updatePickerSelection()
                }
                return nil
            case 36: // Return
                if self.currentCorrections.indices.contains(self.selectedIndex) {
                    self.onCorrectionSelected?(self.currentCorrections[self.selectedIndex])
                }
                return nil
            default:
                return event
            }
        }

        // Monitor Esc key (global — for when another app has focus)
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onDismiss?()
                self?.dismiss()
            }
        }

        // Monitor for clicks outside panel to dismiss (within app)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            let location = event.locationInWindow
            if event.window != panel {
                self.onDismiss?()
                self.dismiss()
            } else if !panel.contentView!.frame.contains(location) {
                self.onDismiss?()
                self.dismiss()
            }
            return event
        }

        // Monitor for clicks outside the app (desktop, other apps) to dismiss
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.onDismiss?()
            self?.dismiss()
        }
    }

    /// No corrections have been configured yet.
    func showEmpty() {
        showMessage(String(localized: "correction_empty_hint"))
    }

    /// Corrections need an AI engine, and none is set up.
    func showNeedsAISetup() {
        showMessage(String(localized: "correction_needs_ai_hint"))
    }

    /// Shared presentation for the panel's single-message states.
    private func showMessage(_ hint: String) {
        dismiss()

        let emptyContent = CorrectionEmptyView(
            hint: hint,
            onDismiss: { [weak self] in
                self?.onDismiss?()
                self?.dismiss()
            }
        )

        let hosting = NSHostingView(rootView: AnyView(emptyContent))

        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 0),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting

        let shadowPadding: CGFloat = 40
        panel.setContentSize(NSSize(width: 380 + shadowPadding * 2, height: 140 + shadowPadding * 2))

        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let panelFrame = panel.frame
            let x = screenFrame.midX - panelFrame.width / 2
            let y = screenFrame.midY - panelFrame.height / 2 + 100
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        self.panel = panel
        self.hostingView = hosting
        installFocusDismissal(for: panel)

        animateIn(panel)
        isVisible = true

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Esc
                self.onDismiss?()
                self.dismiss()
                return nil
            }
            return event
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onDismiss?()
                self?.dismiss()
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            if event.window != panel {
                self.onDismiss?()
                self.dismiss()
            } else if !panel.contentView!.frame.contains(event.locationInWindow) {
                self.onDismiss?()
                self.dismiss()
            }
            return event
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.onDismiss?()
            self?.dismiss()
        }
    }

    func showLoading() {
        guard let panel = panel else { return }

        let loadingContent = CorrectionLoadingView(
            onCancel: { [weak self] in
                self?.onDismiss?()
                self?.dismiss()
            }
        )

        let hosting = NSHostingView(rootView: AnyView(loadingContent))
        let shadowPadding: CGFloat = 40
        panel.contentView = hosting
        panel.setContentSize(NSSize(width: 380 + shadowPadding * 2, height: 120 + shadowPadding * 2))

        // Re-center
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let panelFrame = panel.frame
            let x = screenFrame.midX - panelFrame.width / 2
            let y = screenFrame.midY - panelFrame.height / 2 + 100
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        self.hostingView = hosting
    }

    private func updatePickerSelection() {
        guard let panel = panel else { return }
        let content = CorrectionPickerView(
            corrections: currentCorrections,
            selectedIndex: selectedIndex,
            onSelect: { [weak self] correction in
                self?.onCorrectionSelected?(correction)
            },
            onCancel: { [weak self] in
                self?.onDismiss?()
                self?.dismiss()
            }
        )
        let hosting = NSHostingView(rootView: AnyView(content))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting
        self.hostingView = hosting
    }

    /// A non-activating panel can be key while the source application remains
    /// frontmost. Clicking that application again therefore does not emit an app
    /// activation notification, and global mouse monitors are permission-dependent.
    /// Resigning key status is the reliable signal that focus left this picker.
    private func installFocusDismissal(for panel: KeyablePanel) {
        panel.onResignKey = { [weak self, weak panel] in
            Task { @MainActor [weak self, weak panel] in
                guard let self, self.panel === panel else { return }
                self.panelDidResignKey()
            }
        }
    }

    func panelDidResignKey() {
        guard isVisible else { return }
        onDismiss?()
        dismiss()
    }

    func dismiss() {
        isVisible = false

        // Remove monitors immediately to prevent double-dismiss
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = globalKeyMonitor {
            NSEvent.removeMonitor(monitor)
            globalKeyMonitor = nil
        }

        guard let panel = panel else { return }
        (panel as? KeyablePanel)?.onResignKey = nil
        let hosting = hostingView
        self.panel = nil
        self.hostingView = nil

        animateOut(panel) {
            panel.close()
            _ = hosting // prevent early release
        }
    }
}

// MARK: - Correction Picker View

struct CorrectionPickerView: View {
    let corrections: [Correction]
    let selectedIndex: Int
    let onSelect: (Correction) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(verbatim: "Voicr")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    onCancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Divider()
                .padding(.horizontal, 10)
                .padding(.bottom, 6)

            // Corrections list
            ForEach(Array(corrections.enumerated()), id: \.element.id) { index, correction in
                CorrectionPickerRow(
                    correction: correction,
                    isSelected: index == selectedIndex
                )
                .onTapGesture {
                    onSelect(correction)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(width: 380)
        .modifier(GlassBackgroundModifier())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Correction Picker Row

struct CorrectionPickerRow: View {
    let correction: Correction
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(correction.name)
                .font(.system(size: 13, weight: .medium))

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
        )
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}

// MARK: - Loading View

struct CorrectionLoadingView: View {
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)

            Text("status_processing")
                .font(.body)
                .foregroundStyle(.secondary)

            Spacer()

            Button("cancel") {
                onCancel()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(width: 380)
        .modifier(GlassBackgroundModifier())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Empty State View

struct CorrectionEmptyView: View {
    /// Already-localized message — the panel has two of these states (no
    /// corrections configured, and no AI engine configured).
    let hint: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: "Voicr")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Divider()
                .padding(.horizontal, 10)
                .padding(.bottom, 10)

            Text(verbatim: hint)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
        }
        .frame(width: 380)
        .modifier(GlassBackgroundModifier())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
