import XCTest

@testable import AdshiftBridgeCore

final class ProcessKeyTests: XCTestCase {
  func testTheFirstKeyIsUsed() {
    var key = ProcessKey()

    XCTAssertEqual(key.take("first"), .use)
  }

  func testTheSameKeyAgainChangesNothing() {
    var key = ProcessKey()
    _ = key.take("first")

    XCTAssertEqual(key.take("first"), .keep)
    XCTAssertEqual(key.take("first"), .keep)
  }

  func testAnotherKeyIsNotTakenAndIsReportedOnce() {
    var key = ProcessKey()
    _ = key.take("first")

    XCTAssertEqual(key.take("second"), .keepAndWarn)
    XCTAssertEqual(key.take("second"), .keep)
    XCTAssertEqual(key.take("third"), .keep)
    // The first key is still the one in use.
    XCTAssertEqual(key.take("first"), .keep)
  }
}
