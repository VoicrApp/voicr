import XCTest
import VoicrIntelligence
@testable import Voicr_Desktop

/// A cloud key saves as it's typed, but the engine switches only when Test & Use
/// passes. Users who pasted a key and pressed Done kept their old engine with no
/// hint why. These tests pin when Done stops to offer the new key instead.
@MainActor
final class AIEngineSheetTests: XCTestCase {

    private func offer(
        pane: LLMVendor.Pane = .cloud,
        shown: LLMVendor = .openAI,
        edited: Set<LLMVendor> = [.openAI],
        active: LLMVendor? = .appleIntelligence,
        isTesting: Bool = false,
        configured: Bool = true
    ) -> LLMVendor? {
        AIEngineSheet.vendorAwaitingActivation(
            pane: pane,
            shownCloudVendor: shown,
            editedVendors: edited,
            activeVendor: active,
            isTesting: isTesting,
            isConfigured: { _ in configured }
        )
    }

    func testOffersAnEditedKeyThatIsNotInUse() {
        XCTAssertEqual(offer(), .openAI)
    }

    func testOffersWhenNoEngineIsActiveYet() {
        XCTAssertEqual(offer(active: nil), .openAI)
    }

    /// Browsing to a vendor whose key was saved earlier is not a pending change.
    func testDoesNotOfferAVendorThatWasOnlyViewed() {
        XCTAssertNil(offer(edited: []))
        XCTAssertNil(offer(shown: .anthropic, edited: [.openAI]))
    }

    func testDoesNotOfferTheEngineAlreadyInUse() {
        XCTAssertNil(offer(active: .openAI))
    }

    func testDoesNotOfferIncompleteFields() {
        XCTAssertNil(offer(configured: false))
    }

    /// A running test promotes the vendor itself when it passes.
    func testDoesNotOfferWhileATestIsRunning() {
        XCTAssertNil(offer(isTesting: true))
    }

    func testDoesNotOfferFromOtherPanes() {
        XCTAssertNil(offer(pane: .onDevice))
        XCTAssertNil(offer(pane: .ollama))
    }

    // MARK: - Test result copy

    /// An account with no credit used to read "try again shortly", which never works.
    func testNoCreditIsNotDescribedAsRateLimiting() {
        let noCredit = ConnectionTestCopy.message(for: .insufficientCredit)
        XCTAssertFalse(noCredit.isEmpty)
        XCTAssertNotEqual(noCredit, ConnectionTestCopy.message(for: .rateLimited))
    }
}
