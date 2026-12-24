import XCTest
@testable import SPCore

final class AppCommandsTests: XCTestCase {
    func testBasics() {
        XCTAssertEqual(AppCommands.resolve("open instagram")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open instagram")?.scheme, "instagram://app")
        XCTAssertEqual(AppCommands.resolve("launch the instagram")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open instagran")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open insta")?.name, "instagram")
        XCTAssertEqual(AppCommands.resolve("open whats app")?.name, "whatsapp")
        XCTAssertEqual(AppCommands.resolve("OPEN Maps")?.name, "maps")
        XCTAssertEqual(AppCommands.resolve("open mail")?.name, "mail")
    }

    func testNeverLaunchesByAccident() {
        XCTAssertNil(AppCommands.resolve("open the moon"))
        XCTAssertNil(AppCommands.resolve("instagram"))
        XCTAssertNil(AppCommands.resolve("call instagram"))
        XCTAssertNil(AppCommands.resolve(""))
        XCTAssertNil(AppCommands.resolve("open"))
    }

    func testExactIsStrict() {
        XCTAssertEqual(AppCommands.exact("Open Instagram")?.name, "instagram")
        XCTAssertNil(AppCommands.exact("open instagran"))
        XCTAssertNil(AppCommands.exact("open snap"))
        XCTAssertNil(AppCommands.exact("open"))
        for a in AppCommands.apps {
            XCTAssertFalse(AppCommands.apps.contains { $0.name != a.name && $0.name.hasPrefix(a.name) }, a.name)
        }
    }

    func testEveryAppHasABundleID() {
        XCTAssertEqual(Set(AppCommands.apps.map(\.name)), Set(AppCommands.bundles.keys))
    }

    func testHandoffLink() {
        XCTAssertEqual(AppCommands.handoff("WHAT'S THE WEATHER & TIME ")?.absoluteString,
                       "shortcuts://run-shortcut?name=Silent%20Ask&input=text&text=what's%20the%20weather%20%26%20time")
        XCTAssertNil(AppCommands.handoff("  "))
    }

    func testPhrasesMatchTheWebList() throws {
        // docs/phrases_open_apps.txt is the web app's list; the two apps must offer the same commands.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/phrases_open_apps.txt")
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
            .map(String.init).filter { !$0.isEmpty && !$0.hasPrefix("#") }
        XCTAssertEqual(lines, AppCommands.phrases)
    }
}
