import SwiftUI
import XCTest
@testable import Voicr_Desktop

final class DictationPanelComponentsTests: XCTestCase {

    // MARK: - WaveformBars.displayHeight

    func testSilenceIsFlat() {
        XCTAssertEqual(WaveformBars.displayHeight(for: 0), 0)
    }

    func testTypicalSpeechIsClearlyVisible() {
        // ~-28 dB average power, normal speaking voice.
        XCTAssertEqual(WaveformBars.displayHeight(for: 0.04), 0.32, accuracy: 0.001)
    }

    func testLoudInputCapsAtFullHeight() {
        XCTAssertEqual(WaveformBars.displayHeight(for: 1), 1)
        XCTAssertEqual(WaveformBars.displayHeight(for: 0.5), 1)
    }

    func testNegativeLevelIsFlat() {
        XCTAssertEqual(WaveformBars.displayHeight(for: -0.2), 0)
    }

    // MARK: - ElapsedTimeText.format

    func testFormatsSecondsAndMinutes() {
        XCTAssertEqual(ElapsedTimeText.format(0), "0:00")
        XCTAssertEqual(ElapsedTimeText.format(7.9), "0:07")
        XCTAssertEqual(ElapsedTimeText.format(65), "1:05")
        XCTAssertEqual(ElapsedTimeText.format(600), "10:00")
    }

    func testNegativeIntervalFormatsAsZero() {
        XCTAssertEqual(ElapsedTimeText.format(-3), "0:00")
    }
}

// MARK: - LayerAnimated

/// The loading effects must run in Core Animation, not as SwiftUI animations
/// that re-render on the main thread every frame.
@MainActor
final class LayerAnimatedTests: XCTestCase {
    private func host(_ view: NSView, width: CGFloat = 200, height: CGFloat = 40) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        // ARC owns the window; close() must not release it a second time.
        window.isReleasedWhenClosed = false
        view.frame = NSRect(x: 0, y: 0, width: width, height: height)
        window.contentView?.addSubview(view)
        view.layoutSubtreeIfNeeded()
        return window
    }

    func testSweepInstallsARepeatingMaskAnimation() {
        let view = LayerAnimatedView(effect: .sweep, content: Text(verbatim: "Hello"))
        let window = host(view)
        defer { window.close() }

        let mask = view.sweepMaskForTesting
        XCTAssertTrue(view.layer?.mask === mask)
        // Three content widths wide, starting two widths to the left.
        XCTAssertEqual(mask.frame, CGRect(x: -400, y: 0, width: 600, height: 40))
        let animation = mask.animation(forKey: LayerAnimatedView<Text>.animationKey) as? CABasicAnimation
        XCTAssertEqual(animation?.keyPath, "transform.translation.x")
        XCTAssertEqual(animation?.toValue as? CGFloat, 400)
        XCTAssertEqual(animation?.repeatCount, .infinity)
    }

    func testSweepFollowsWidthChanges() {
        let view = LayerAnimatedView(effect: .sweep, content: Text(verbatim: "Hello"))
        let window = host(view)
        defer { window.close() }

        view.frame.size.width = 300
        view.layoutSubtreeIfNeeded()

        let mask = view.sweepMaskForTesting
        XCTAssertEqual(mask.frame.width, 900)
        let animation = mask.animation(forKey: LayerAnimatedView<Text>.animationKey) as? CABasicAnimation
        XCTAssertEqual(animation?.toValue as? CGFloat, 600)
    }

    func testPulseAnimatesOpacity() {
        let view = LayerAnimatedView(effect: .pulse, content: Image(systemName: "sparkles"))
        let window = host(view, width: 20, height: 20)
        defer { window.close() }

        let animation = view.layer?.animation(forKey: LayerAnimatedView<Image>.animationKey) as? CABasicAnimation
        XCTAssertEqual(animation?.keyPath, "opacity")
        XCTAssertEqual(animation?.autoreverses, true)
        XCTAssertEqual(animation?.repeatCount, .infinity)
        XCTAssertNil(view.layer?.mask)
    }

    func testNoAnimationBeforeTheViewIsInAWindow() {
        let view = LayerAnimatedView(effect: .pulse, content: Image(systemName: "sparkles"))
        view.frame = NSRect(x: 0, y: 0, width: 20, height: 20)
        view.layoutSubtreeIfNeeded()
        XCTAssertNil(view.layer?.animation(forKey: LayerAnimatedView<Image>.animationKey))
    }

    func testWrappedTextFillsTheProposedWidthAndGrowsInHeight() {
        let long = String(repeating: "Вроде немного лучше получилось. ", count: 8)
        let view = LayerAnimatedView(
            effect: .sweep,
            content: Text(long)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
        )
        let oneLine = view.fittingSize(for: ProposedViewSize(width: 10_000, height: nil))
        let wrapped = view.fittingSize(for: ProposedViewSize(width: 352, height: nil))

        XCTAssertEqual(wrapped.width, 352)
        XCTAssertGreaterThan(wrapped.height, oneLine.height * 3)
    }

    func testFixedSizeContentReportsItsOwnSize() {
        let view = LayerAnimatedView(
            effect: .pulse,
            content: Color.red.frame(width: 8, height: 8)
        )
        let size = view.fittingSize(for: ProposedViewSize(width: nil, height: nil))
        XCTAssertEqual(size, CGSize(width: 8, height: 8))
    }
}
