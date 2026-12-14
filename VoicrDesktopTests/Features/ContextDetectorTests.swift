import XCTest
@testable import Voicr_Desktop

final class ContextDetectorTests: XCTestCase {

    // MARK: - Init

    func testCanBeInstantiated() {
        let detector = ContextDetector()
        XCTAssertNotNil(detector)
    }

    // MARK: - detectContext

    func testDetectContextReturnsAppContext() {
        let detector = ContextDetector()
        let context = detector.detectContext()
        // Should always return a non-nil AppContext (though fields may be nil)
        XCTAssertNotNil(context)
    }

    func testDetectContextHasBundleIdentifier() {
        let detector = ContextDetector()
        let context = detector.detectContext()
        // When running in test host, there should be a frontmost app
        // The test host itself is an app
        XCTAssertNotNil(context.bundleIdentifier)
    }

    func testDetectContextHasAppName() {
        let detector = ContextDetector()
        let context = detector.detectContext()
        XCTAssertNotNil(context.appName)
    }

    // MARK: - AppContext

    func testAppContextWithValues() {
        let context = AppContext(bundleIdentifier: "com.test.app", appName: "Test App")
        XCTAssertEqual(context.bundleIdentifier, "com.test.app")
        XCTAssertEqual(context.appName, "Test App")
    }

    func testAppContextWithNilValues() {
        let context = AppContext(bundleIdentifier: nil, appName: nil)
        XCTAssertNil(context.bundleIdentifier)
        XCTAssertNil(context.appName)
    }
}
