import XCTest

/// Plays Settings > Try it and photographs the Dynamic Island over the Home Screen, for simulator pictures in CI.
final class IslandTests: XCTestCase {
    func testDemo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        for i in 0..<30 {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: URL(fileURLWithPath: "/tmp/ui/island\(String(format: "%02d", i)).png"))
            usleep(300_000)
        }
    }
}
