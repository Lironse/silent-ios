import XCTest

/// Experiment driver: taps the notification prompt, goes Home and photographs what floats there.
final class LabTests: XCTestCase {
    private func run(_ mode: String, shots: Int, allow: Bool) {
        let app = XCUIApplication(), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-lab", "demo", "-surface", mode]
        app.launch()
        if allow { let b = board.buttons["Allow"]; if b.waitForExistence(timeout: 10) { b.tap() } }
        for i in 0..<shots {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ui/\(mode)\(String(format: "%02d", i)).png"))
            usleep(300_000)
        }
    }
    func testIsland() { run("island", shots: 26, allow: false) }
    func testNotify() { run("banner", shots: 24, allow: true) }
}
