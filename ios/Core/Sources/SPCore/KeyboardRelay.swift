import Foundation

/// The Silent keyboard cannot use the camera, so the app reads the lips and the PC server passes the words back
/// (server/keyboard.py). This file is what the keyboard and the app share: the URLs, the replies and how text is put in.
enum KeyboardRelay {
    /// `raw` is the PC link Silent's settings hold (it ends in ?k=<key>); the key goes on every request.
    static func url(_ raw: String, path: String, query: [String: String] = [:]) -> URL? {
        guard var c = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = c.scheme, ["http", "https"].contains(scheme), c.host != nil else { return nil }
        let key = c.queryItems?.first(where: { $0.name == "k" })?.value
        var items = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        if let key { items.append(URLQueryItem(name: "k", value: key)) }
        c.path = path
        c.queryItems = items.isEmpty ? nil : items
        return c.url
    }

    struct Reply: Equatable {
        var taken = false, done = false
        var text = "", error = ""
        var rev = 0
    }

    static func reply(_ data: Data) -> Reply? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], o["ok"] as? Bool == true else { return nil }
        return Reply(taken: o["taken"] as? Bool ?? false, done: o["done"] as? Bool ?? false,
                     text: o["text"] as? String ?? "", error: o["error"] as? String ?? "", rev: o["rev"] as? Int ?? 0)
    }

    /// The answer to arming: a request id, or the reason there is none.
    static func armed(_ data: Data) -> (id: Int?, error: String) {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return (nil, "bad_reply") }
        if o["ok"] as? Bool == true, let id = o["id"] as? Int { return (id, "") }
        return (nil, o["error"] as? String ?? "bad_reply")
    }

    /// What the keyboard shows for an error the app or the server reported.
    static func message(for error: String) -> String {
        switch error {
        case "app_offline": return "Silent isn't running. Press the Action Button (Start Silent Keyboard), then try again."
        case "": return ""
        case "bad_reply": return "The PC answered something unexpected. Is run-phone.bat running?"
        default: return error
        }
    }

    /// The text to type at the cursor: starts a sentence with a capital, and gets a space in front when the cursor sits
    /// right behind a word. `before` is what the text field holds before the cursor.
    static func insertion(_ text: String, after before: String?) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        let b = before ?? ""
        let trimmed = b.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.hasSuffix("\n") || [".", "!", "?"].contains(where: { trimmed.hasSuffix($0) }) {
            t = t.prefix(1).uppercased() + t.dropFirst()
        }
        if let last = b.last, !last.isWhitespace { t = " " + t }
        return t
    }
}
