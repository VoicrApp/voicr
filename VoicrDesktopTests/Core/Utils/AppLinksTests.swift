import XCTest
@testable import Voicr_Desktop

/// The update check must stay off unless a build explicitly configures a feed,
/// so source builds and forks never poll voicr.pro or advertise the official DMG.
final class AppLinksTests: XCTestCase {

    private func feed(_ value: Any?) -> URL? {
        var info: [String: Any] = [:]
        if let value { info[AppLinks.updateFeedInfoKey] = value }
        return AppLinks.updateFeedURL(from: info)
    }

    // MARK: - Update feed

    func testOfficialFeedIsAccepted() {
        XCTAssertEqual(feed("https://voicr.pro/version.json")?.absoluteString, "https://voicr.pro/version.json")
    }

    func testSurroundingWhitespaceIsIgnored() {
        XCTAssertEqual(feed("  https://voicr.pro/version.json\n")?.host, "voicr.pro")
    }

    func testLocalHTTPFeedIsAcceptedForWebsiteDevelopment() {
        XCTAssertNotNil(feed("http://localhost:3000/version.json"))
    }

    func testMissingKeyDisablesTheCheck() {
        XCTAssertNil(feed(nil))
        XCTAssertNil(AppLinks.updateFeedURL(from: nil))
    }

    func testEmptySettingDisablesTheCheck() {
        XCTAssertNil(feed(""))
        XCTAssertNil(feed("   "))
    }

    func testUnexpandedBuildSettingDisablesTheCheck() {
        XCTAssertNil(feed("$(VOICR_UPDATE_FEED_URL)"))
    }

    func testNonWebURLsAreRejected() {
        XCTAssertNil(feed("file:///tmp/version.json"))
        XCTAssertNil(feed("voicr.pro/version.json"))
        XCTAssertNil(feed("https://"))
    }

    func testNonStringValueIsRejected() {
        XCTAssertNil(feed(42))
    }

    /// Tests run inside a Debug build, which never sets a feed.
    @MainActor
    func testDebugBuildHasNoUpdateFeed() {
        XCTAssertNil(AppLinks.updateFeed)
        XCTAssertFalse(UpdateService.shared.isEnabled)
    }

    // MARK: - Open-source links and notices

    func testSourceLinksPointAtThePublicRepository() {
        XCTAssertEqual(URL(string: AppLinks.sourceCode)?.host, "github.com")
        XCTAssertTrue(AppLinks.newIssue.hasPrefix(AppLinks.sourceCode + "/issues/"))
    }

    /// MIT and Apache-2.0 require third-party notices to ship with the binary.
    func testThirdPartyNoticesShipInTheAppBundle() throws {
        let notices = try XCTUnwrap(AcknowledgementsSheet.loadNotices())
        XCTAssertTrue(notices.contains("WhisperKit"))
        XCTAssertTrue(notices.contains("Copyright (c) 2024 argmax, inc."))
        XCTAssertTrue(notices.contains("Apache License"))
    }
}
