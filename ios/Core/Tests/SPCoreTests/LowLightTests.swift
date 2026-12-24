import XCTest
@testable import SPCore

final class LowLightTests: XCTestCase {
    func feed(_ l: inout LowLight, _ v: Double, _ n: Int) -> Int { (0..<n).filter { _ in l.feed(v) }.count }

    func testSwitchesAfterHalfASecondOfDark() {
        var l = LowLight()
        XCTAssertEqual(feed(&l, 0.1, LowLight.framesToSwitch - 1), 0)
        XCTAssertFalse(l.dark)
        XCTAssertEqual(feed(&l, 0.1, 1), 1)
        XCTAssertTrue(l.dark)
    }

    func testAPassingShadowDoesNothing() {
        var l = LowLight()
        for _ in 0..<5 { _ = feed(&l, 0.1, 8); _ = feed(&l, 0.5, 1) }
        XCTAssertFalse(l.dark)
    }

    func testStaysDarkInsideTheBand() {
        var l = LowLight()
        _ = feed(&l, 0.1, 12)
        XCTAssertTrue(l.dark)
        _ = feed(&l, 0.25, 100)  // brighter than the entry level, below the exit level
        XCTAssertTrue(l.dark)
        _ = feed(&l, 0.4, 12)
        XCTAssertFalse(l.dark)
    }

    func testGamma() {
        XCTAssertEqual(LowLight.gamma(forLuma: 0.6), 1)       // never darkens
        XCTAssertEqual(LowLight.gamma(forLuma: 0.01), 0.6)    // capped
        XCTAssertEqual(LowLight.gamma(forLuma: 0.3), log(0.42) / log(0.3), accuracy: 1e-9)
    }

    func testMeanLuma() {
        var px = [UInt8](repeating: 0, count: 8 * 8 * 4)
        for i in stride(from: 0, to: px.count, by: 4) { px[i] = 255; px[i + 1] = 255; px[i + 2] = 255; px[i + 3] = 255 }
        let v = px.withUnsafeBytes { LowLight.meanLuma(bgra: $0.baseAddress!, bytesPerRow: 32, x: 0, y: 0, w: 8, h: 8, step: 2) }
        XCTAssertEqual(v, 1, accuracy: 1e-9)
    }
}
