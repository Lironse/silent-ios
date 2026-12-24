import XCTest
@testable import SPCore

/// Same cases as tests/test_uplink.mjs, so the app and the web page keep the same pixels.
final class MouthSquareTests: XCTestCase {
    let face: [[Double]] = [[130, 180], [190, 180], [160, 215], [160, 245]]

    func testMatchesTheWebPage() {
        let s = MouthSquare.rect(face, width: 320, height: 427)
        XCTAssertEqual([s.x, s.y, s.w, s.h], [75, 160, 170, 170])
    }

    func testStaysInsideTheFrame() {
        let e = MouthSquare.rect(face.map { [$0[0] + 130, $0[1] + 170] }, width: 320, height: 427)
        XCTAssertLessThanOrEqual(e.x + e.w, 320)
        XCTAssertLessThanOrEqual(e.y + e.h, 427)
        let out = MouthSquare.rect(face.map { [$0[0] + 900, $0[1]] }, width: 320, height: 427)
        XCTAssertGreaterThanOrEqual(out.w, 1)
        XCTAssertGreaterThanOrEqual(out.h, 1)
    }
}
