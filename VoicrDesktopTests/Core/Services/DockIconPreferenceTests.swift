import XCTest
@testable import Voicr_Desktop

final class DockIconPreferenceTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "DockIconPreferenceTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testShownByDefault() {
        XCTAssertTrue(DockIconPreference.isShown(in: defaults))
    }

    func testHidingPersists() {
        DockIconPreference.store(false, in: defaults)
        XCTAssertFalse(DockIconPreference.isShown(in: defaults))
    }

    func testShowingAgainPersists() {
        DockIconPreference.store(false, in: defaults)
        DockIconPreference.store(true, in: defaults)
        XCTAssertTrue(DockIconPreference.isShown(in: defaults))
    }

    func testShownMapsToRegularApp() {
        XCTAssertEqual(DockIconPreference.activationPolicy(showInDock: true), .regular)
    }

    /// Accessory apps have no Dock icon; the menu bar icon still opens the window.
    func testHiddenMapsToAccessoryApp() {
        XCTAssertEqual(DockIconPreference.activationPolicy(showInDock: false), .accessory)
    }
}
