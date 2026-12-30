import Foundation

/// The PC server link, e.g. the https link run-phone.bat prints (it ends in ?k=<key>). Stored on the phone.
enum Settings {
    private static let key = "serverURL"
    static var serverURL: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: key) }
    }

    /// Minutes the pill stays up after a command, so the next press works without Silent coming to the front.
    /// Only useful from iOS 26, where the Action Button command can run behind the current app.
    static var stayMinutes: Int {
        get {
            if let v = UserDefaults.standard.object(forKey: "stayMinutes") as? Int { return v }
            if #available(iOS 26.0, *) { return 2 }
            return 0
        }
        set { UserDefaults.standard.set(newValue, forKey: "stayMinutes") }
    }

    /// The first-run setup was finished.
    static var setUp: Bool {
        get { UserDefaults.standard.bool(forKey: "setUp") }
        set { UserDefaults.standard.set(newValue, forKey: "setUp") }
    }

    /// Pass words that name no app to the "Silent Ask" shortcut. Off until the user has made that shortcut.
    static var handoff: Bool {
        get { UserDefaults.standard.bool(forKey: "handoff") }
        set { UserDefaults.standard.set(newValue, forKey: "handoff") }
    }

    /// Search the App Store for "open <name>" when the name is not a known app, and offer what it finds. Sends the guessed
    /// name (nothing else) to Apple. On unless turned off.
    static var appLookup: Bool {
        get { UserDefaults.standard.object(forKey: "appLookup") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "appLookup") }
    }

    /// Answer the Silent keyboard after every command too, not only when Start Silent Keyboard was run. Keeps the pill and
    /// camera up for at least 30 minutes, so it is off unless asked for.
    static var keyboardOn: Bool {
        get { UserDefaults.standard.bool(forKey: "keyboardOn") }
        set { UserDefaults.standard.set(newValue, forKey: "keyboardOn") }
    }

    /// Base URL parts for the websocket and the REST calls. Keeps the access key (?k=) on every request.
    static func endpoints(_ raw: String = serverURL) -> (ws: URL, api: (String) -> URL)? {
        guard var c = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = c.scheme, ["http", "https"].contains(scheme), c.host != nil else { return nil }
        let key = c.queryItems?.first(where: { $0.name == "k" })?.value
        c.queryItems = key.map { [URLQueryItem(name: "k", value: $0)] }
        func build(_ path: String, _ scheme: String) -> URL {
            var d = c
            d.scheme = scheme
            d.path = path
            return d.url!
        }
        let wsScheme = scheme == "https" ? "wss" : "ws"
        return (build("/ws", wsScheme), { build($0, scheme) })
    }
}
