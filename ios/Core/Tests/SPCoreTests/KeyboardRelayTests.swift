import XCTest
@testable import SPCore

final class KeyboardRelayTests: XCTestCase {
    func testURLKeepsTheKeyAndAddsQuery() {
        let u = KeyboardRelay.url(" https://x.trycloudflare.com/?k=abc ", path: "/api/kb/wait", query: ["timeout": "20", "after": "3"])
        XCTAssertEqual(u?.absoluteString, "https://x.trycloudflare.com/api/kb/wait?after=3&timeout=20&k=abc")
        XCTAssertEqual(KeyboardRelay.url("http://192.168.1.5:8000", path: "/api/kb/arm")?.absoluteString, "http://192.168.1.5:8000/api/kb/arm")
        XCTAssertNil(KeyboardRelay.url("not a link", path: "/"))
        XCTAssertNil(KeyboardRelay.url("ftp://x.com", path: "/"))
    }

    func testReplies() {
        let r = KeyboardRelay.reply(Data(#"{"ok":true,"taken":true,"text":"hi","done":true,"error":"","rev":4}"#.utf8))
        XCTAssertEqual(r, KeyboardRelay.Reply(taken: true, done: true, text: "hi", error: "", rev: 4))
        XCTAssertNil(KeyboardRelay.reply(Data(#"{"ok":false}"#.utf8)))
        XCTAssertEqual(KeyboardRelay.armed(Data(#"{"ok":true,"id":7}"#.utf8)).id, 7)
        XCTAssertEqual(KeyboardRelay.armed(Data(#"{"ok":false,"error":"app_offline"}"#.utf8)).error, "app_offline")
        XCTAssertEqual(KeyboardRelay.armed(Data("nope".utf8)).error, "bad_reply")
    }

    func testInsertion() {
        XCTAssertEqual(KeyboardRelay.insertion("hello there", after: nil), "Hello there")
        XCTAssertEqual(KeyboardRelay.insertion("  hello there \n", after: ""), "Hello there")
        XCTAssertEqual(KeyboardRelay.insertion("how are you", after: "Hi Dana."), " How are you")
        XCTAssertEqual(KeyboardRelay.insertion("how are you", after: "Hi Dana. "), "How are you")
        XCTAssertEqual(KeyboardRelay.insertion("and you", after: "Hi Dana, how are you"), " and you")
        XCTAssertEqual(KeyboardRelay.insertion("and you", after: "line\n"), "And you")
        XCTAssertEqual(KeyboardRelay.insertion("   ", after: "x"), "")
    }
}
