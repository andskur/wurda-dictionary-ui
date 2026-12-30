import XCTest
@testable import WurdaDictionaryCore

final class ScreenLoadGateTests: XCTestCase {
    private struct SampleKey: Equatable, Sendable {
        let id: String
        let packGeneration: Int
    }

    func testInitialStateRequiresLoadWithoutClearing() {
        let gate = ScreenLoadGate<SampleKey>()
        let key = SampleKey(id: "dr-42", packGeneration: 1)

        XCTAssertTrue(gate.shouldLoad(for: key))
        XCTAssertFalse(gate.shouldClearExistingContent(for: key))
        XCTAssertFalse(gate.hasLoadedSuccessfully)
        XCTAssertNil(gate.loadedKey)
    }

    func testSameKeyDoesNotReloadAfterSuccess() {
        var gate = ScreenLoadGate<SampleKey>()
        let key = SampleKey(id: "dr-42", packGeneration: 1)

        gate.markLoaded(for: key)

        XCTAssertFalse(gate.shouldLoad(for: key))
        XCTAssertFalse(gate.shouldClearExistingContent(for: key))
        XCTAssertTrue(gate.hasLoadedSuccessfully)
    }

    func testDifferentKeyOrPackRequiresLoadAndClear() {
        var gate = ScreenLoadGate<SampleKey>()
        let first = SampleKey(id: "dr-42", packGeneration: 1)
        let otherID = SampleKey(id: "g-88", packGeneration: 1)
        let nextPack = SampleKey(id: "dr-42", packGeneration: 2)

        gate.markLoaded(for: first)

        XCTAssertTrue(gate.shouldLoad(for: otherID))
        XCTAssertTrue(gate.shouldClearExistingContent(for: otherID))

        XCTAssertTrue(gate.shouldLoad(for: nextPack))
        XCTAssertTrue(gate.shouldClearExistingContent(for: nextPack))
    }

    func testFailureAllowsRetryWithoutClearingSameKey() {
        var gate = ScreenLoadGate<SampleKey>()
        let key = SampleKey(id: "dr-42", packGeneration: 1)

        gate.markLoaded(for: key)
        gate.markFailed(for: key)

        XCTAssertTrue(gate.shouldLoad(for: key))
        XCTAssertFalse(gate.shouldClearExistingContent(for: key))
        XCTAssertFalse(gate.hasLoadedSuccessfully)
    }

    func testResetClearsAllTracking() {
        var gate = ScreenLoadGate<SampleKey>()
        let key = SampleKey(id: "dr-42", packGeneration: 1)

        gate.markLoaded(for: key)
        gate.reset()

        XCTAssertTrue(gate.shouldLoad(for: key))
        XCTAssertFalse(gate.shouldClearExistingContent(for: key))
        XCTAssertNil(gate.loadedKey)
    }
}
