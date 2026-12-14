import XCTest
@testable import Voicr_Desktop

@MainActor
final class AppDelegateTests: XCTestCase {

    // MARK: - Init

    func testCanBeInstantiated() {
        let delegate = AppDelegate()
        XCTAssertNotNil(delegate)
    }

    // MARK: - Initial State

    func testAppStateInitiallyNil() {
        let delegate = AppDelegate()
        XCTAssertNil(delegate.appState)
    }

    func testModelContainerInitiallyNil() {
        let delegate = AppDelegate()
        XCTAssertNil(delegate.modelContainer)
    }

    func testStatusItemControllerInitiallyNil() {
        let delegate = AppDelegate()
        XCTAssertNil(delegate.statusItemController)
    }

    // MARK: - AppState Assignment

    func testAppStateCanBeSet() {
        let delegate = AppDelegate()
        let appState = AppState()
        delegate.appState = appState
        XCTAssertNotNil(delegate.appState)
    }

    // MARK: - ModelContainer Assignment

    func testModelContainerCanBeSet() throws {
        let delegate = AppDelegate()
        let container = try makeTestModelContainer()
        delegate.modelContainer = container
        XCTAssertNotNil(delegate.modelContainer)
    }

    // MARK: - Update Status Icon

    func testUpdateStatusIconWithoutControllerDoesNotCrash() {
        let delegate = AppDelegate()
        // statusItemController is nil, should not crash
        delegate.updateStatusIcon(.idle)
        delegate.updateStatusIcon(.recording)
        delegate.updateStatusIcon(.processing)
        delegate.updateStatusIcon(.error)
        delegate.updateStatusIcon(.completed)
    }

    // MARK: - Main window lifecycle

    func testAttachingMainWindowRetainsItAndPreventsReleaseOnClose() {
        let delegate = AppDelegate()
        weak var retainedWindow: NSWindow?

        autoreleasepool {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = true
            retainedWindow = window

            delegate.attachMainWindow(window)

            XCTAssertFalse(window.isReleasedWhenClosed)
            XCTAssertTrue(delegate.mainWindow === window)
        }

        XCTAssertNotNil(retainedWindow)
        delegate.mainWindow?.close()
    }

    func testOpenMainWindowShowsTheRetainedWindowAgain() {
        let delegate = AppDelegate()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        delegate.attachMainWindow(window)
        window.orderOut(nil)

        delegate.openMainWindow()

        XCTAssertTrue(window.isVisible)
        window.close()
    }

    func testDockReopenShowsTheWindowWhenNoneIsVisible() {
        let delegate = AppDelegate()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        delegate.attachMainWindow(window)
        window.orderOut(nil)

        let handled = delegate.applicationShouldHandleReopen(
            NSApp,
            hasVisibleWindows: false
        )

        XCTAssertTrue(handled)
        XCTAssertTrue(window.isVisible)
        window.close()
    }
}
