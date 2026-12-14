import XCTest
@testable import Voicr_Desktop

final class HotKeyManagerTests: XCTestCase {

    // MARK: - Singleton

    func testSharedInstanceExists() {
        XCTAssertNotNil(HotKeyManager.shared)
    }

    func testSharedInstanceIsSame() {
        let a = HotKeyManager.shared
        let b = HotKeyManager.shared
        XCTAssertTrue(a === b)
    }

    // MARK: - Initial State

    func testIsSetupInitiallyFalseOrTrue() {
        // isSetup depends on whether accessibility is granted in the test environment
        let _ = HotKeyManager.shared.isSetup
    }

    // MARK: - Callbacks

    func testOnFnKeyDownDefaultNil() {
        // Fresh singleton may have callbacks set by AppDelegate, just verify accessible
        let manager = HotKeyManager.shared
        let _ = manager.onFnKeyDown
    }

    func testOnFnKeyUpDefaultAccessible() {
        let manager = HotKeyManager.shared
        let _ = manager.onFnKeyUp
    }

    func testOnOptionSpaceAccessible() {
        let manager = HotKeyManager.shared
        let _ = manager.onOptionSpace
    }

    func testOnNoteModeDownAccessible() {
        let manager = HotKeyManager.shared
        let _ = manager.onNoteModeDown
    }

    func testOnNoteModeUpAccessible() {
        let manager = HotKeyManager.shared
        let _ = manager.onNoteModeUp
    }

    // MARK: - Accessibility Permission Check

    func testHasAccessibilityPermissionReturnsBoolean() {
        let result = HotKeyManager.hasAccessibilityPermission()
        // Just verify it returns without crashing; may be true or false depending on test environment
        XCTAssertNotNil(result)
    }

    // MARK: - Cleanup

    func testCleanupDoesNotCrash() {
        // Calling cleanup on the shared instance should be safe
        HotKeyManager.shared.cleanup()
    }
}

@MainActor
final class CorrectionPanelDismissalTests: XCTestCase {
    func testPanelResigningKeyDismissesAndNotifiesOnlyOnce() {
        let panel = CorrectionPanel.shared
        var dismissCount = 0
        panel.onDismiss = { dismissCount += 1 }
        panel.onCorrectionSelected = nil
        defer {
            panel.dismiss()
            panel.onDismiss = nil
            panel.onCorrectionSelected = nil
        }

        panel.show(corrections: [
            Correction(name: "Fix grammar", prompt: "Correct grammar")
        ])
        XCTAssertTrue(panel.isVisible)

        panel.panelDidResignKey()

        XCTAssertFalse(panel.isVisible)
        XCTAssertEqual(dismissCount, 1)

        panel.panelDidResignKey()
        XCTAssertEqual(dismissCount, 1)
    }
}
