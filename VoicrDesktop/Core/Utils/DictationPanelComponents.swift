import AppKit
import SwiftUI

// MARK: - Waveform

/// Live mic-level bars for the listening state. Newest level on the right.
struct WaveformBars: View {
    let levels: [Float]
    var color: Color = .accentColor

    var body: some View {
        GeometryReader { geo in
            let count = max(levels.count, 1)
            let spacing: CGFloat = 2
            let barWidth = max(1, (geo.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                    Capsule()
                        .fill(color)
                        .frame(width: barWidth, height: max(3, geo.size.height * Self.displayHeight(for: level)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.easeOut(duration: 0.08), value: levels)
        .accessibilityHidden(true)
    }

    /// Speech sits around 0.02–0.3 linear amplitude. A square root spreads that
    /// range across the bar height so normal speech is clearly visible.
    static func displayHeight(for level: Float) -> CGFloat {
        CGFloat(min(1, sqrt(max(level, 0)) * 1.6))
    }
}

// MARK: - Elapsed time

/// `m:ss` since `since`, ticking once a second.
struct ElapsedTimeText: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            Text(Self.format(context.date.timeIntervalSince(since)))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    static func format(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Recording dot

/// Small "live" indicator. Pulses unless Reduce Motion is on.
struct PulsingDot: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .pulsing(active: !reduceMotion)
            .accessibilityHidden(true)
    }
}

// MARK: - Core Animation effects

extension View {
    /// A soft highlight sweeping left to right across the content. With Reduce
    /// Motion (`active == false`) the content is simply dimmed.
    @ViewBuilder
    func shimmering(active: Bool = true) -> some View {
        if active {
            LayerAnimated(.sweep) { self }
        } else {
            opacity(0.55)
        }
    }

    /// Fades the content in and out. Static with Reduce Motion.
    @ViewBuilder
    func pulsing(active: Bool = true) -> some View {
        if active {
            LayerAnimated(.pulse) { self }
        } else {
            self
        }
    }
}

/// Runs a looping effect on `content` with Core Animation.
///
/// A SwiftUI `repeatForever` animation re-renders on the main thread every
/// frame, and on macOS 26 each of those frames can block the main thread until
/// the window server has displayed the previous one (RenderBox shared
/// surfaces). While transcription or polishing ran, that froze the whole
/// dictation for 10–30 s. Here SwiftUI renders the content once and the render
/// server runs the animation, so the main thread stays idle.
struct LayerAnimated<Content: View>: NSViewRepresentable {
    enum Effect {
        case sweep
        case pulse
    }

    let effect: Effect
    let content: Content

    init(_ effect: Effect, @ViewBuilder content: () -> Content) {
        self.effect = effect
        self.content = content()
    }

    func makeNSView(context: Context) -> LayerAnimatedView<Content> {
        LayerAnimatedView(effect: effect, content: content)
    }

    func updateNSView(_ view: LayerAnimatedView<Content>, context: Context) {
        view.hosting.rootView = content
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: LayerAnimatedView<Content>,
        context: Context
    ) -> CGSize? {
        nsView.fittingSize(for: proposal)
    }
}

final class LayerAnimatedView<Content: View>: NSView {
    let hosting: NSHostingController<Content>
    private let effect: LayerAnimated<Content>.Effect
    /// Alpha mask for `.sweep`: three content widths wide, bright in the middle.
    private let sweepMask = CAGradientLayer()
    private var sweptWidth: CGFloat = 0

    static var animationKey: String { "voicr.layerAnimated" }

    init(effect: LayerAnimated<Content>.Effect, content: Content) {
        self.effect = effect
        hosting = NSHostingController(rootView: content)
        // SwiftUI sizes this view through sizeThatFits; the hosted view must
        // not add its own size constraints on top.
        hosting.sizingOptions = []
        super.init(frame: .zero)
        wantsLayer = true
        hosting.view.frame = bounds
        hosting.view.autoresizingMask = [.width, .height]
        addSubview(hosting.view)

        if effect == .sweep {
            sweepMask.startPoint = CGPoint(x: 0, y: 0.5)
            sweepMask.endPoint = CGPoint(x: 1, y: 0.5)
            sweepMask.colors = [0.4, 0.4, 1, 0.4, 0.4].map {
                NSColor.black.withAlphaComponent($0).cgColor
            }
            sweepMask.locations = [0, 0.4, 0.5, 0.6, 1]
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The content's size for a SwiftUI proposal. Unspecified dimensions are
    /// measured unconstrained; a flexible dimension falls back to the proposal.
    func fittingSize(for proposal: ProposedViewSize) -> CGSize {
        let size = hosting.sizeThatFits(in: CGSize(
            width: proposal.width ?? .greatestFiniteMagnitude,
            height: proposal.height ?? .greatestFiniteMagnitude
        ))
        let unbounded = CGFloat(1_000_000)
        return CGSize(
            width: size.width < unbounded ? size.width : (proposal.width ?? 0),
            height: size.height < unbounded ? size.height : (proposal.height ?? 0)
        )
    }

    override func layout() {
        super.layout()
        startAnimation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        startAnimation()
    }

    /// Installs the looping animation. Layout re-runs it so the sweep always
    /// spans the current width.
    private func startAnimation() {
        guard window != nil, let layer, bounds.width > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        switch effect {
        case .sweep:
            let width = bounds.width
            // Starts two widths left of the content, so the bright band enters
            // from the left edge and leaves past the right one.
            sweepMask.frame = CGRect(x: -2 * width, y: 0, width: 3 * width, height: bounds.height)
            if layer.mask !== sweepMask {
                layer.mask = sweepMask
            }
            // Layout runs often; restart only when the travel distance changed.
            guard width != sweptWidth || sweepMask.animation(forKey: Self.animationKey) == nil else { return }
            sweptWidth = width
            let sweep = CABasicAnimation(keyPath: "transform.translation.x")
            sweep.fromValue = 0
            sweep.toValue = 2 * width
            sweep.duration = 1.4
            sweep.timingFunction = CAMediaTimingFunction(name: .linear)
            sweep.repeatCount = .infinity
            sweepMask.add(sweep, forKey: Self.animationKey)

        case .pulse:
            guard layer.animation(forKey: Self.animationKey) == nil else { return }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1
            pulse.toValue = 0.35
            pulse.duration = 0.8
            pulse.autoreverses = true
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.repeatCount = .infinity
            layer.add(pulse, forKey: Self.animationKey)
        }
    }

    /// Testing only.
    var sweepMaskForTesting: CAGradientLayer { sweepMask }
}

/// Skeleton lines shown while transcription runs.
struct ShimmerPlaceholderLines: View {
    var active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach([330.0, 280.0, 170.0], id: \.self) { width in
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: width, height: 9)
            }
        }
        .shimmering(active: active)
        .accessibilityHidden(true)
    }
}
