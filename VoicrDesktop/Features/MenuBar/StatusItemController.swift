import AppKit

/// Manages the NSStatusItem with animated icons for different app states
@MainActor
class StatusItemController {
    enum VisualState: Equatable {
        case idle
        case recording
        case recordingNote
        case processing
        case completed
        case error
    }

    let statusItem: NSStatusItem
    var onStatusChange: (() -> Void)?
    private var animationTimer: Timer?
    private var transientTimer: Timer?
    private var animationFrame: Int = 0
    private(set) var visualState: VisualState = .idle

    private let iconSize: CGFloat = 18

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.toolTip = "Voicr"
        updateIcon()
    }

    // MARK: - Status Updates

    /// Called directly to update the visual state
    func setStatus(_ newState: VisualState) {
        onStatusChange?()

        switch newState {
        case .idle:
            if visualState == .processing {
                setTransientState(.completed)
            } else if visualState != .completed && visualState != .error {
                setVisualState(.idle)
            }
        case .completed:
            setTransientState(.completed)
        case .error:
            setTransientState(.error)
        default:
            setVisualState(newState)
        }
    }

    private func setVisualState(_ state: VisualState) {
        transientTimer?.invalidate()
        transientTimer = nil
        visualState = state
        restartAnimation()
    }

    private func setTransientState(_ state: VisualState) {
        transientTimer?.invalidate()
        transientTimer = nil
        visualState = state
        restartAnimation()

        transientTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.setVisualState(.idle)
            }
        }
    }

    // MARK: - Animation

    private func restartAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
        animationFrame = 0
        stopSpinner()

        switch visualState {
        case .idle, .completed, .error:
            updateIcon()
        case .recording, .recordingNote:
            updateIcon()
            animationTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.animationFrame += 1
                    self?.updateIcon()
                }
            }
        case .processing:
            updateIcon()
            startSpinner()
        }
    }

    /// Testing only: whether the icon image is being redrawn on a timer.
    var hasRedrawTimer: Bool { animationTimer != nil }

    /// Testing only.
    var isSpinning: Bool {
        spinnerLayer.superlayer != nil && spinnerLayer.animation(forKey: Self.spinKey) != nil
    }

    // MARK: - Processing spinner

    private static let spinKey = "voicr.spin"

    /// The processing arc, rotated by Core Animation in the render server.
    ///
    /// Never redraw the icon image to animate it: on macOS 26 every status-item
    /// image change is a fenced scene update to Control Center. The old 80 ms
    /// image spinner sent ~12 a second, and main-thread stalls of 10–30 s began
    /// exactly when it started. This layer is added once per dictation.
    private lazy var spinnerLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        let arc = CGMutablePath()
        arc.addArc(
            center: CGPoint(x: iconSize / 2, y: iconSize / 2),
            radius: 8.0,
            startAngle: 0,
            endAngle: 120 * .pi / 180,
            clockwise: false
        )
        layer.path = arc
        layer.fillColor = nil
        layer.strokeColor = NSColor.systemBlue.cgColor
        layer.lineWidth = 1.5
        layer.lineCap = .round
        return layer
    }()

    private func startSpinner() {
        guard let button = statusItem.button else { return }
        button.wantsLayer = true
        guard let host = button.layer else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spinnerLayer.frame = CGRect(
            x: button.bounds.midX - iconSize / 2,
            y: button.bounds.midY - iconSize / 2,
            width: iconSize,
            height: iconSize
        )
        spinnerLayer.contentsScale = button.window?.backingScaleFactor ?? 2
        host.addSublayer(spinnerLayer)
        CATransaction.commit()

        // Same speed as the old spinner: 15° every 80 ms.
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = 2 * CGFloat.pi
        spin.duration = 1.92
        spin.repeatCount = .infinity
        spinnerLayer.add(spin, forKey: Self.spinKey)
    }

    private func stopSpinner() {
        guard spinnerLayer.superlayer != nil else { return }
        spinnerLayer.removeAnimation(forKey: Self.spinKey)
        spinnerLayer.removeFromSuperlayer()
    }

    private func updateIcon() {
        let image = NSImage(size: NSSize(width: iconSize, height: iconSize), flipped: false) { [self] rect in
            self.drawIcon(in: rect)
            return true
        }
        image.isTemplate = (visualState == .idle)
        statusItem.button?.image = image
    }

    // MARK: - Drawing

    private func drawIcon(in rect: NSRect) {
        let cx = rect.midX
        let cy = rect.midY

        switch visualState {
        case .idle:
            drawVoicrLogo(cx: cx, cy: cy, color: .black)
        case .recording:
            let isPulseHigh = animationFrame % 2 == 0
            let alpha: CGFloat = isPulseHigh ? 1.0 : 0.55
            let color = NSColor(red: 1.0, green: 0.55, blue: 0.0, alpha: alpha)
            drawVoicrLogo(cx: cx, cy: cy, color: color)
        case .recordingNote:
            let isPulseHigh = animationFrame % 2 == 0
            let alpha: CGFloat = isPulseHigh ? 1.0 : 0.55
            drawVoicrLogo(cx: cx, cy: cy, color: NSColor.systemBlue.withAlphaComponent(alpha))
        case .processing:
            // The spinning arc is `spinnerLayer`, not part of the image.
            drawVoicrLogo(cx: cx, cy: cy, color: NSColor.systemBlue.withAlphaComponent(0.3))
        case .completed:
            drawVoicrLogo(cx: cx, cy: cy, color: .systemGreen)
        case .error:
            drawVoicrLogo(cx: cx, cy: cy, color: .systemRed)
        }
    }

    /// The Voicr logo: bold V inside a thick open-top circle (mic head)
    private func drawVoicrLogo(cx: CGFloat, cy: CGFloat, color: NSColor) {
        // Extra thick circle arc (open at bottom) — mic head
        let circleRadius: CGFloat = 7.5
        let circleWidth: CGFloat = 2.8

        let arcPath = NSBezierPath()
        arcPath.appendArc(
            withCenter: NSPoint(x: cx, y: cy - 1.0),
            radius: circleRadius,
            startAngle: -30,
            endAngle: 210,
            clockwise: false
        )
        arcPath.lineWidth = circleWidth
        arcPath.lineCapStyle = .round
        color.setStroke()
        arcPath.stroke()

        // Extra bold V — shifted down, chunky
        let vStrokeWidth: CGFloat = 3.0
        let vTipY = cy - 6.0
        let vTopY = cy + 0.5
        let vSpread: CGFloat = 3.2

        let vPath = NSBezierPath()
        vPath.move(to: NSPoint(x: cx - vSpread, y: vTopY))
        vPath.line(to: NSPoint(x: cx, y: vTipY))
        vPath.line(to: NSPoint(x: cx + vSpread, y: vTopY))
        vPath.lineWidth = vStrokeWidth
        vPath.lineCapStyle = .round
        vPath.lineJoinStyle = .round
        color.setStroke()
        vPath.stroke()
    }

    // MARK: - Cleanup

    func cleanup() {
        animationTimer?.invalidate()
        animationTimer = nil
        transientTimer?.invalidate()
        transientTimer = nil
        stopSpinner()
        onStatusChange = nil
    }
}
