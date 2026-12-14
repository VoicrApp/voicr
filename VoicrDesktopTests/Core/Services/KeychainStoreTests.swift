import XCTest
@testable import Voicr_Desktop

/// Round-trips against the real Keychain. The test host is signed the same way
/// as a debug build and carries no keychain-access-group entitlement, the
/// condition under which the old data-protection-keychain store dropped every
/// write (`errSecMissingEntitlement`) and cloud API keys never saved.
final class KeychainStoreTests: XCTestCase {
    /// Unique per test, so a run never touches a real `ai.<vendor>.<field>` item.
    private var account = ""

    override func setUp() {
        super.setUp()
        account = "test.\(UUID().uuidString)"
    }

    override func tearDown() {
        KeychainStore.set(nil, for: account)
        super.tearDown()
    }

    func testStoredValueReadsBack() {
        XCTAssertTrue(KeychainStore.set("sk-test-value", for: account))
        XCTAssertEqual(KeychainStore.value(for: account), "sk-test-value")
    }

    func testSecondWriteReplacesTheValue() {
        KeychainStore.set("sk-first", for: account)
        XCTAssertTrue(KeychainStore.set("sk-second", for: account))
        XCTAssertEqual(KeychainStore.value(for: account), "sk-second")
    }

    func testPastedWhitespaceIsTrimmed() {
        KeychainStore.set("  sk-pasted\n", for: account)
        XCTAssertEqual(KeychainStore.value(for: account), "sk-pasted")
    }

    func testEmptyValueRemovesTheItem() {
        KeychainStore.set("sk-test-value", for: account)
        XCTAssertTrue(KeychainStore.set("   ", for: account))
        XCTAssertNil(KeychainStore.value(for: account))
    }

    func testMissingItemReadsAsNil() {
        XCTAssertNil(KeychainStore.value(for: account))
    }
}
